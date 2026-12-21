#include "MaktabahVector.h"
#include <onnxruntime_cxx_api.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <vector>

namespace {
struct Model {
    Ort::Env env{ORT_LOGGING_LEVEL_WARNING, "maktabah-query"};
    Ort::SessionOptions options;
    Ort::Session session{nullptr};

    explicit Model(const char *path) {
        options.SetIntraOpNumThreads(1);
        options.SetInterOpNumThreads(1);
        options.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_BASIC);
        options.DisableCpuMemArena();
        session = Ort::Session(env, path, options);
    }

    void query(const int64_t *ids, size_t n, float *output) {
        if (!n || n > 512) throw std::invalid_argument("Invalid token count");
        const std::array<int64_t,2> shape{1, static_cast<int64_t>(n)};
        std::vector<int64_t> tokens(ids, ids+n), mask(n, 1), types(n, 0);
        auto memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
        std::vector<Ort::Value> inputs;
        for (auto buffer : {&tokens, &mask, &types})
            inputs.emplace_back(Ort::Value::CreateTensor<int64_t>(memory,buffer->data(),n,shape.data(),2));
        const char *names[] = {"input_ids","attention_mask","token_type_ids"};
        const char *outputs[] = {"last_hidden_state"};
        auto result = session.Run(Ort::RunOptions{nullptr}, names, inputs.data(), 3, outputs, 1);
        const auto dims = result[0].GetTensorTypeAndShapeInfo().GetShape();
        if (dims != std::vector<int64_t>{1, static_cast<int64_t>(n),384})
            throw std::runtime_error("Expected [1,tokens,384] hidden state");
        const float *hidden = result[0].GetTensorData<float>();
        std::fill_n(output,384,0.0f);
        // Single unpadded sequence: every attention-mask element is one.
        for (size_t i=0; i<n; ++i)
            for (size_t j=0; j<384; ++j) output[j] += hidden[i*384+j];
        float norm2=0;
        for (size_t j=0; j<384; ++j) {
            output[j] /= static_cast<float>(n);
            norm2 += output[j]*output[j];
        }
        const float norm=std::sqrt(norm2);
        if (!(norm>0 && std::isfinite(norm))) throw std::runtime_error("Invalid embedding norm");
        for (size_t j=0; j<384; ++j) output[j] /= norm;
    }
};
}

void *mq_model_open(const char *path, char *error, size_t capacity) {
    try { return new Model(path); }
    catch (const std::exception &e) { std::snprintf(error,capacity,"%s",e.what()); return nullptr; }
}
int mq_model_query(void *handle,const int64_t *ids,size_t n,float *out,char *error,size_t capacity) {
    try { static_cast<Model *>(handle)->query(ids,n,out); return 1; }
    catch (const std::exception &e) { std::snprintf(error,capacity,"%s",e.what()); return 0; }
}
void mq_model_close(void *handle) { delete static_cast<Model *>(handle); }
