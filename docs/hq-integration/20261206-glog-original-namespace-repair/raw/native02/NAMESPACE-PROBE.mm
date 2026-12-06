#import "glog-umbrella.h"
constexpr int GLOG_INFO = -1;
static_assert(GLOG_INFO == -1);
static_assert(google::GLOG_INFO == 0 && google::GLOG_WARNING == 1 && google::GLOG_ERROR == 2 && google::GLOG_FATAL == 3);
static_assert(sizeof(google::LogSeverity) == sizeof(int));
void (*init_logging)(const char*) = &google::InitGoogleLogging;
int (*set_vlog)(const char*, int) = &google::SetVLOGLevel;
void original_logging_macros() { LOG(INFO) << "namespace check"; VLOG(1) << "vlog check"; }
