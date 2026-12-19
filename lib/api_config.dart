class ApiConfig {
  // maccms-go 后端地址（API 前缀）
  // 示例：http://192.168.1.10/api  或 https://your-domain.com/api
  static const String baseUrl = 'http://2026.homes/api';

  // 后端不可用时是否回退本地 Mock 数据
  static const bool enableMockFallback = false;

  // 请求超时（秒）
  static const int timeoutSeconds = 8;

  // 登录后写入的 token（用于需要鉴权的接口，如收藏/历史/任务）
  static String authToken = '';
}
