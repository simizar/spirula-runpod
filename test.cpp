#include <cmath>
#include <iostream>
#include <vector>
#include <popsift/features.h>
#include <popsift/popsift.h>
int main() {
    try {
        const int w = 1024, h = 768;
        std::vector<float> image(w * h);
        for (int y = 0; y < h; ++y)
            for (int x = 0; x < w; ++x)
                image[y * w + x] = static_cast<float>(0.5 + 0.23 * std::sin(x * 0.11) * std::cos(y * 0.07) + ((x / 37 + y / 29) % 2) * 0.23);
        // The same settings as LichtFeld's src/slam/gpu_service.cpp.
        popsift::Config config;
        config.setMode(popsift::Config::PopSift);
        config.setGaussMode(popsift::Config::VLFeat_Compute);
        config.setDescMode(popsift::Config::Loop);
        config.setNormMode(popsift::Config::RootSift);
        PopSift sift(config, popsift::Config::ExtractingMode, PopSift::FloatImages);
        auto* job = sift.enqueue(w, h, image.data());
        auto* features = job->get();
        std::cout << "OK: " << features->getFeatureCount() << " features\n";
        delete features;
        delete job;
        sift.uninit();
    } catch (const std::exception& e) {
        std::cout << "FAILED: " << e.what() << "\n";
        return 1;
    }
}
