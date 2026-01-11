class ConfigConstants {
  ConfigConstants._();

  static List manifestRepos = [
    "SteamAutoCracks/ManifestHub",
    "muhamedfarqad/ManifestAndLuaDB",
  ];

  static String manifestRepo = "SteamAutoCracks/ManifestHub";

  static List gitDownloadSources = [
    // 腾讯云函数源（第一优先）
    "https://1310997226-bsxcxby70w.ap-chengdu.tencentscf.com/?appid={sha}",
    // 原始GitHub源
    "https://raw.githubusercontent.com/{repo}/{sha}/{path}",
  ];

  static String dllDownloadUrl =
      "https://update.wudrm.com/xinput1_4.dll";

  static String updateJsonUrl =
      "https://raw.githubusercontent.com/muhamedfarqad/sp-dll/main/update.json";

  static String githubBaseUrl = "https://api.github.com";
  static String steamApiSearchUrl =
      "https://store.steampowered.com/api/storesearch/?";
  static String steamPassWebSite = "https://progmfr.github.io/steampass/";
  static String instagramUrl = "https://instagram.com/muhamedfarqad/";
  static String telegramUrl = "https://t.me/rwxrw";
  static String githubUrl = "https://github.com/progmfr/steampassapp/";
}