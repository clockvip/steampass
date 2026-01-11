import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as path;

class DepotKeysHelper {
  static final Dio _dio = Dio();
  
  // 多个密钥源，按优先级排序
  static final List<String> _sources = [
    'https://raw.githubusercontent.com/SteamAutoCracks/SteamAutoCrack/refs/heads/main/DepotKeys.json', // SAC库
  ];

  // 获取本地缓存目录
  static Future<String> get _cacheDir async {
    final appData = Platform.environment['APPDATA'] ??
        (path.join(await _getUserHome(), 'AppData', 'Roaming'));
    return path.join(appData, 'SteamPass', 'DepotKeys');
  }

  static Future<String> _getUserHome() async {
    final userHome = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '.';
    return userHome;
  }

  static Future<String> get _cacheFile async {
    final dir = await _cacheDir;
    return path.join(dir, 'depotkeys.json');
  }

  // 保存到本地缓存
  static Future<void> _saveToCache(Map<String, String> keys) async {
    try {
      final file = File(await _cacheFile);
      final dir = file.parent;
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final jsonData = jsonEncode(keys);
      await file.writeAsString(jsonData);
      print('密钥已保存到本地缓存: ${file.path}');
    } catch (e) {
      print('保存缓存失败: $e');
    }
  }

  // 从本地缓存读取
  static Future<Map<String, String>?> _readFromCache() async {
    try {
      final file = File(await _cacheFile);
      if (await file.exists()) {
        final content = await file.readAsString();
        final Map<String, dynamic> jsonMap = jsonDecode(content);
        final Map<String, String> keys = {};
        jsonMap.forEach((key, value) => keys[key] = value.toString());
        
        if (keys.isNotEmpty) {
          print('从本地缓存读取 ${keys.length} 个密钥');
          return keys;
        }
      }
    } catch (e) {
      print('读取缓存失败: $e');
    }
    return null;
  }

  static Future<Map<String, String>> fetchKeys({bool redownload = false}) async {
    // 如果不强制重新下载，先尝试从缓存读取
    if (!redownload) {
      final cachedKeys = await _readFromCache();
      if (cachedKeys != null && cachedKeys.isNotEmpty) {
        return cachedKeys;
      }
    }
    
    Exception? lastError;
    
    for (String url in _sources) {
      try {
        print('正在尝试密钥源: $url');
        Response response = await _dio.get(
          url,
          options: Options(
            responseType: ResponseType.plain,
            headers: {
              'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
            },
          ),
        );
        
        if (response.statusCode == 200 && response.data != null) {
          final responseStr = response.data.toString().trim();
          
          // 验证JSON格式
          if (responseStr.isEmpty || 
              (!responseStr.startsWith('{') && !responseStr.startsWith('['))) {
            print('密钥源 [$url] 返回非JSON内容');
            continue;
          }
          
          Map<String, dynamic> jsonMap = jsonDecode(responseStr);
          Map<String, String> keys = {};
          jsonMap.forEach((key, value) => keys[key] = value.toString());
          
          if (keys.isNotEmpty) {
            print('成功从 $url 获取 ${keys.length} 个密钥');
            
            // 保存到缓存
            await _saveToCache(keys);
            
            return keys;
          }
        }
      } catch (e) {
        lastError = e as Exception;
        print('密钥源 [$url] 失败: $e');
        continue; // 尝试下一个源
      }
    }
    
    // 所有网络源都失败，尝试从缓存读取（即使之前失败）
    if (redownload) {
      final cachedKeys = await _readFromCache();
      if (cachedKeys != null && cachedKeys.isNotEmpty) {
        print('网络源失败，使用缓存的 ${cachedKeys.length} 个密钥');
        return cachedKeys;
      }
    }
    
    throw lastError ?? Exception('所有密钥源均失败，请检查网络连接');
  }
}