#!/usr/bin/env python3
"""Wait for LichtFeld's training, save the results to Google Drive, then stop this Pod.

Closing the window or pressing Ctrl+C cancels it. The Pod is stopped only if every step
before that succeeded, because stopping erases the container disk with the results.
"""
import json
import os
import pwd
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

RESULTS = Path("/home/studio/Spirula_Output")
UPLOAD = "/usr/local/bin/upload-gdrive.sh"
# LichtFeld's own control server; it only listens inside the Pod.
LICHTFELD = os.environ.get("LICHTFELD_MCP_URL", "http://127.0.0.1:45677/mcp")
RUNPOD = os.environ.get("RUNPOD_REST_URL", "https://rest.runpod.io/v1")
POLL = float(os.environ.get("STOP_WHEN_DONE_POLL", 15))
GRACE = int(os.environ.get("STOP_WHEN_DONE_GRACE", 180))
# While LichtFeld is busy it answers late. Give up only when it is gone for good.
MAX_SILENCE = 20 * POLL


class Unreachable(Exception):
    pass


def say(text=""):
    print(text, flush=True)


def give_up(text):
    say()
    say(text)
    say("Podは止めていません。料金がかかり続けるので、終わったら手で止めてください。")
    sys.exit(1)


def post(url, body, headers, timeout, method="POST"):
    data = None if body is None else json.dumps(body).encode()
    # Proxy settings must not redirect a request to the Pod itself.
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({})) if "127.0.0.1" in url else urllib.request
    call = opener.open if hasattr(opener, "open") else opener.urlopen
    with call(urllib.request.Request(url, data=data, headers=headers, method=method), timeout=timeout) as answer:
        return answer.read()


def lichtfeld(tool, arguments, timeout=60):
    headers = {"Content-Type": "application/json"}
    try:
        for name, params in (
            ("initialize", {"protocolVersion": "2025-03-26", "capabilities": {},
                            "clientInfo": {"name": "stop-when-done", "version": "1"}}),
            ("tools/call", {"name": tool, "arguments": arguments}),
        ):
            answer = json.loads(post(LICHTFELD, {"jsonrpc": "2.0", "id": 1, "method": name, "params": params},
                                     headers, timeout))
    except (OSError, ValueError) as error:
        raise Unreachable(error) from error
    if "error" in answer:
        raise RuntimeError(answer["error"].get("message", answer["error"]))
    result = answer["result"].get("structuredContent") or {}
    # A failed training is reported with its "error", which flags the whole answer.
    if answer["result"].get("isError") and "status" not in result:
        raise RuntimeError(result.get("error", "unknown error"))
    return result


def training():
    job = lichtfeld("runtime_job_describe", {"job_id": "training.main", "include_output": False})
    job = job.get("job", job)
    details = job.get("details") or {}
    return (job.get("status", "unknown"), int(details.get("current_iteration") or 0),
            int(details.get("total_iterations") or 0), details.get("eta_seconds") or 0, job.get("error", ""))


def wait_for_training():
    """Returns the iteration count of a run that reached its end."""
    started = False
    silent_since = None
    last_line = ""
    while True:
        try:
            status, iteration, total, eta, error = training()
        except (Unreachable, RuntimeError):
            silent_since = silent_since or time.monotonic()
            if time.monotonic() - silent_since > MAX_SILENCE:
                give_up("LichtFeld Studioと通信できなくなりました。落ちていないか確認してください。")
            time.sleep(POLL)
            continue
        silent_since = None
        if status == "failed":
            give_up(f"学習がエラーで終わりました: {error}")
        if status == "finished":
            if total and iteration >= total:
                say()
                return iteration
            give_up(f"学習は途中で止められました（{iteration:,} / {total:,} 回）。")
        if status in ("starting", "running", "paused", "stopping"):
            started = True
            line = f"学習中 {iteration:,} / {total:,} 回"
            if status == "paused":
                line += "（一時停止中）"
            elif eta > 0:
                line += f"  残り約 {int(eta // 3600)}時間{int(eta % 3600 // 60):02d}分"
        elif started:
            give_up("学習が終わる前に、データセットが閉じられました。")
        else:
            line = "学習が始まるのを待っています。LichtFeld Studioで学習を開始してください。"
        if sys.stdout.isatty():
            print(f"\r\033[K{line}", end="", flush=True)
        elif line != last_line:
            say(line)
        last_line = line
        time.sleep(POLL)


def export_model(iteration):
    RESULTS.mkdir(exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M", time.gmtime(time.time() + 9 * 3600))  # Japan
    path = RESULTS / f"Model_{iteration}_{stamp}.ply"
    say(f"学習結果を書き出しています: {path.name}")
    for attempt in range(5):
        try:
            # "Model" is the trained splat; without it LichtFeld exports what is selected.
            lichtfeld("scene_export_ply", {"path": str(path), "nodes": ["Model"]}, timeout=1800)
            break
        except (Unreachable, RuntimeError) as error:
            if attempt == 4:
                give_up(f"学習結果を書き出せませんでした: {error}")
            time.sleep(POLL)
    with path.open("rb") as file:
        if file.read(3) != b"ply" or path.stat().st_size < 1000:
            give_up("書き出したファイルが壊れています。")
    say(f"書き出しました（{path.stat().st_size / 1e6:,.0f} MB）。")


def pod_request(method, suffix=""):
    pod = os.environ["RUNPOD_POD_ID"]
    # Without a User-Agent of its own, Python is refused by some web front ends.
    headers = {"Authorization": f"Bearer {os.environ['RUNPOD_API_KEY']}", "User-Agent": "spirula-runpod"}
    return post(f"{RUNPOD}/pods/{pod}{suffix}", None, headers, 60, method)


def stop_pod():
    for attempt in range(5):
        try:
            pod_request("POST", "/stop")
            say("停止を依頼しました。まもなくこの画面は切れます。")
            time.sleep(600 if GRACE else 0)
            return
        except urllib.error.HTTPError as error:
            problem = f"HTTP {error.code} {error.read(300).decode(errors='replace')}"
            if error.code in (400, 401, 403, 404):
                break
        except OSError as error:
            problem = str(error)
        time.sleep(POLL)
    give_up(f"Runpodに停止を断られました（{problem}）。結果はDriveに保存済みです。")


def main():
    if pwd.getpwuid(os.getuid()).pw_name != "studio":
        sys.exit("studioユーザーの端末で実行してください。")
    say("学習が終わったら、結果をGoogle Driveへ保存して、このPodを止めます。")
    say("やめるときは、このウィンドウを閉じるか Ctrl+C を押してください。")
    say()
    if not os.environ.get("RUNPOD_POD_ID") or not os.environ.get("RUNPOD_API_KEY"):
        give_up("RunpodのPodの情報が見つからないため、自動では止められません。")
    try:
        pod_request("GET")
    except urllib.error.HTTPError as error:
        say(f"注意：Runpodへの確認が HTTP {error.code} でした。最後に止められない可能性があります。")
    except OSError as error:
        say(f"注意：Runpodに接続できませんでした（{error}）。最後に止められない可能性があります。")
    # Better to learn about a broken Drive setting now than after hours of training.
    if subprocess.run(["rclone", "lsf", "gdrive:", "--max-depth", "1"], stdout=subprocess.DEVNULL, timeout=300,
                      env={**os.environ, "RCLONE_CONFIG": "/home/studio/.config/rclone/rclone.conf"}).returncode:
        give_up("Google Driveに接続できません。先に「Google Driveへ保存」が動くか確認してください。")

    if "--now" in sys.argv[1:]:
        say("学習は待たずに、いまある成果物を保存して止めます。")
    else:
        export_model(wait_for_training())
    say()
    if subprocess.run([UPLOAD]).returncode:
        give_up("Google Driveへの保存に失敗しました。")
    say()
    say("Podを止めると、このデスクトップのデータは消えます。止めたくないときは Ctrl+C を押してください。")
    for left in range(GRACE, 0, -1):
        if sys.stdout.isatty():
            print(f"\r\033[KPod停止まであと {left} 秒", end="", flush=True)
        elif left % 60 == 0:
            say(f"Pod停止まで {left} 秒")
        time.sleep(1)
    say()
    stop_pod()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        say()
        say("取り消しました。Podは止めていません。")
        sys.exit(130)
