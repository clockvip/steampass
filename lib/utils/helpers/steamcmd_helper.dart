
import 'dart:convert';
import 'package:dio/dio.dart';

class SteamCmdHelper {
  static final Dio _dio = Dio();
  
  // 多个API源，按优先级尝试
  static final List<String> _apiSources = [
    'https://api.steamcmd.net/v1/info', // 备选源
  ];

  static Future<Map<String, dynamic>> fetchGameData(String appId) async {
    Exception? lastError;
    
    // 尝试所有API源
    for (final baseUrl in _apiSources) {
      try {
        print('正在请求Steam API: $baseUrl/$appId');
        Response response = await _dio.get(
          '$baseUrl/$appId',
          options: Options(
            responseType: ResponseType.plain,
            headers: {
              'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
            },
            receiveTimeout: const Duration(seconds: 30),
          ),
        );
        
        print('Steam API响应状态码: ${response.statusCode}');
        
        if (response.statusCode != 200) {
          throw Exception('Steam API返回错误状态码: ${response.statusCode}');
        }
        
        final responseData = response.data.toString().trim();
        
        if (responseData.isEmpty) {
          throw Exception('API返回空数据');
        }
        
        // 解析JSON
        Map<String, dynamic> fullData = jsonDecode(responseData);
        
        // 检查不同的API响应格式
        Map<String, dynamic>? gameData;
        
        if (baseUrl.contains('steam.ddxnb.cn')) {
          // steam.ddxnb.cn 格式
          if (fullData['status'] != 'success') {
            throw Exception('API请求失败: ${fullData['status']}');
          }
          
          Map<String, dynamic>? data = fullData['data'];
          if (data == null) {
            throw Exception('API返回数据格式错误: 缺少data字段');
          }
          
          gameData = data[appId];
        } else {
          // steamcmd.net 格式
          Map<String, dynamic>? data = fullData['data'];
          if (data == null) {
            throw Exception('API返回数据格式错误: 缺少data字段');
          }
          
          gameData = data[appId];
        }
        
        if (gameData == null) {
          throw Exception('未找到游戏 $appId 的数据');
        }
        
        print('成功从 $baseUrl 获取游戏数据');
        return gameData;
      } catch (e) {
        lastError = e as Exception;
        print('API源 $baseUrl 失败: $e');
        continue; // 尝试下一个源
      }
    }
    
    throw lastError ?? Exception('所有API源均失败');
  }

  // 解析出 depotid -> manifestid 映射（改进版）
  static Map<String, String> parseDepotManifests(Map<String, dynamic> gameData) {
    final Map<String, String> result = {};
    
    try {
      final Map<String, dynamic>? depots = gameData['depots'] as Map<String, dynamic>?;
      
      if (depots == null || depots.isEmpty) {
        print('警告：游戏数据中没有仓库信息');
        return result;
      }
      
      print('找到 ${depots.length} 个仓库');
      
      // 特别处理主游戏可能对应的depot
      // 有些游戏的主游戏也是一个depot
      final String appId = gameData['_appid']?.toString() ?? '';
      
      depots.forEach((depotId, depotInfo) {
        // 只处理纯数字的depotId
        if (!RegExp(r'^\d+$').hasMatch(depotId)) {
          return;
        }
        
        try {
          final Map<String, dynamic>? depotMap = depotInfo as Map<String, dynamic>?;
          if (depotMap != null) {
            // 尝试多种manifest路径
            String? manifestId;
            
            // 1. 先尝试 public.gid
            final Map<String, dynamic>? manifests = depotMap['manifests'] as Map<String, dynamic>?;
            if (manifests != null) {
              final Map<String, dynamic>? public = manifests['public'] as Map<String, dynamic>?;
              manifestId = public?['gid']?.toString();
            }
            
            // 2. 如果上面没有，尝试其他路径
            if (manifestId == null || manifestId.isEmpty) {
              manifestId = depotMap['manifest']?.toString() ??
                          depotMap['gid']?.toString() ??
                          depotMap['id']?.toString();
            }
            
            if (manifestId != null && manifestId.isNotEmpty) {
              result[depotId] = manifestId;
              print('仓库 $depotId -> 清单 $manifestId');
              
              // 如果这个depot ID就是appId，记录一下
              if (depotId == appId) {
                print('主游戏对应仓库: $depotId');
              }
            }
          }
        } catch (e) {
          print('解析仓库 $depotId 时出错: $e');
        }
      });
      
      print('成功解析 ${result.length} 个仓库清单');
      return result;
    } catch (e) {
      print('解析仓库清单时出错: $e');
      return result;
    }
  }

  // 解析DLC列表
  static List<String> parseDlcList(Map<String, dynamic> gameData) {
    final Set<String> dlcIds = {};
    
    try {
      // 1. 从common.listofdlc中提取
      final Map<String, dynamic>? common = gameData['common'] as Map<String, dynamic>?;
      if (common != null) {
        final String? listStr = common['listofdlc']?.toString();
        if (listStr != null && listStr.isNotEmpty) {
          final matches = RegExp(r'\d+').allMatches(listStr);
          for (final match in matches) {
            dlcIds.add(match.group(0)!);
          }
        }
      }
      
      // 2. 从extended.listofdlc中提取
      final Map<String, dynamic>? extended = gameData['extended'] as Map<String, dynamic>?;
      if (extended != null) {
        final String? listStr = extended['listofdlc']?.toString();
        if (listStr != null && listStr.isNotEmpty) {
          final matches = RegExp(r'\d+').allMatches(listStr);
          for (final match in matches) {
            dlcIds.add(match.group(0)!);
          }
        }
      }
      
      // 3. 从depots.dlc中提取
      final Map<String, dynamic>? depots = gameData['depots'] as Map<String, dynamic>?;
      if (depots != null && depots.containsKey('dlc')) {
        final dynamic dlcData = depots['dlc'];
        if (dlcData is Map<String, dynamic>) {
          dlcIds.addAll(dlcData.keys.where((key) => RegExp(r'^\d+$').hasMatch(key)));
        }
      }
      
      // 4. 从dlc字典中提取
      final Map<String, dynamic>? dlcMap = gameData['dlc'] as Map<String, dynamic>?;
      if (dlcMap != null) {
        dlcIds.addAll(dlcMap.keys.where((key) => RegExp(r'^\d+$').hasMatch(key)));
      }
      
      // 转换为列表并排序
      final dlcList = dlcIds.toList()
        ..sort((a, b) => int.parse(a).compareTo(int.parse(b)));
      
      print('找到 ${dlcList.length} 个DLC: ${dlcList.length > 5 ? '${dlcList.take(5).toList()}...' : dlcList}');
      return dlcList;
    } catch (e) {
      print('解析DLC列表失败: $e');
      return [];
    }
  }
}