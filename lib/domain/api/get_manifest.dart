import 'dart:io';

import 'package:dio/dio.dart';
import 'package:steampass/core/service_locator.dart';
import 'package:steampass/domain/data/local/adapters/game_model.dart';
import 'package:steampass/domain/data/models/steam_search_model.dart';
import 'package:steampass/domain/data/repositories/saved_game_repo.dart';
import 'package:steampass/utils/constants/config.dart';
import 'package:path/path.dart' as path;
import 'package:steampass/utils/helpers/registry_search_helper.dart';

final dio = Dio();
GameRepository getGameRepo = getIt<GameRepository>();

Future<String> downloadDllFile() async {
  final steamPath = getSteamPathFromRegistry();
  final dllPath = path.join(steamPath!, 'xinput1_4.dll');
  try {
    final url = ConfigConstants.dllDownloadUrl;
    final res = await dio.download(
      url,
      dllPath,
      options: Options(
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/58.0.3029.110 Safari/537.3',
        },
      ),
    );
    if (res.statusCode == 200) {
      print('DLL file downloaded successfully to $dllPath');

      return "success";
    }
  } on DioException catch (e) {
    print('Error downloading DLL file: ${e.message}');
    if (e.type == DioExceptionType.badResponse) {
      if (e.response!.statusCode == 404) {
        throw ('dLLFileNotFound');
      }
      if (e.response!.statusCode == 429 || e.response!.statusCode == 403) {
        throw ('GithubReachLimit');
      }
    }
    if (e.type == DioExceptionType.connectionError) {
      throw ('connectionError');
    }
  }
  return "error";
}

Future<String> getManifestFiles(
  String appId,
  Function progress,
  Function updateIndicator,
  Function updateProgressFile,
  String steamPath,
  GameItem gameDetails,
) async {
  int completedTask = 1;
  int completedFiles = 0;
  int totalFiles = 1;
  List<String> installedFiles = [];
  
  int totalProgress = 2;
  
  final Directory luaManifestPath = Directory(
    path.join(steamPath, 'config', 'stplug-in'),
  );
  
  if (!await luaManifestPath.exists()) {
    await luaManifestPath.create(recursive: true);
  }
  
  final fileName = '$appId.lua';
  final filePath = path.join(luaManifestPath.path, fileName);
  
  bool downloadSuccess = false;
  
  // 下载源列表，腾讯云函数优先
  final downloadSources = [
    // 腾讯云函数源 - 直接返回lua内容
    "https://1310997226-bsxcxby70w.ap-chengdu.tencentscf.com/?appid={appid}",
    // GitHub Raw 源
    "https://raw.githubusercontent.com/SteamAutoCracks/ManifestHub/{appid}/{appid}.lua",
    // GitHub Raw 备用源
    "https://raw.githubusercontent.com/muhamedfarqad/ManifestAndLuaDB/{appid}/{appid}.lua",
    // jsDelivr CDN
    "https://cdn.jsdelivr.net/gh/SteamAutoCracks/ManifestHub@{appid}/{appid}.lua",
  ];
  
  for (int i = 0; i < downloadSources.length; i++) {
    String finalUrl = downloadSources[i].replaceAll('{appid}', appId);
    
    print("trying: $finalUrl");
    
    try {
      updateProgressFile(fileName);
      
      if (finalUrl.contains('tencentscf.com')) {
        // 特殊处理腾讯云函数 - 使用GET请求获取文本内容
        final response = await dio.get(
          finalUrl,
          options: Options(
            headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
              'Accept': 'text/plain, */*',
            },
            responseType: ResponseType.plain,
            validateStatus: (status) => status == 200,
          ),
        );
        
        if (response.statusCode == 200 && response.data is String) {
          final content = response.data as String;
          
          // 检查内容是否有效
          if (content.isNotEmpty && content.contains('addappid')) {
            // 保存到文件
            await File(filePath).writeAsString(content);
            print("Successfully downloaded from Tencent SCF");
            downloadSuccess = true;
          }
        }
      } else {
        // 其他源使用正常的下载方式
        final response = await dio.download(
          finalUrl,
          filePath,
          options: Options(
            headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
            },
            validateStatus: (status) => status == 200,
          ),
        );
        
        if (response.statusCode == 200) {
          downloadSuccess = true;
        }
      }
      
      if (downloadSuccess) {
        // 验证文件
        final file = File(filePath);
        final fileSize = await file.length();
        final content = await file.readAsString();
        
        if (fileSize > 50 && 
            content.contains('addappid') &&
            content.contains(appId)) {
          
          completedTask++;
          completedFiles++;
          installedFiles.add(filePath);
          
          progress(
            completedFiles / totalFiles * 100,
            totalFiles,
            completedFiles,
          );
          updateIndicator((completedTask / totalProgress) * 100);
          
          print("Successfully downloaded from: $finalUrl");
          break;
        } else {
          print("File validation failed for: $finalUrl");
          await file.delete();
          downloadSuccess = false;
          continue;
        }
      }
      
    } on DioException catch (e) {
      print('Error downloading from source $i: ${e.message}');
      
      if (e.response != null) {
        print('Response status: ${e.response!.statusCode}');
        
        if (e.response!.statusCode == 429 || e.response!.statusCode == 403) {
          if (i == downloadSources.length - 1) {
            throw 'GithubReachLimit';
          }
          continue;
        }
        
        if (e.response!.statusCode == 404) {
          if (i == downloadSources.length - 1) {
            throw 'errorManifestNotFound';
          }
          continue;
        }
      }
      
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        if (i == downloadSources.length - 1) {
          throw 'connectionError';
        }
        continue;
      }
      
      if (i == downloadSources.length - 1) {
        throw 'Failed to download: ${e.message}';
      }
      
    } catch (e) {
      print('Unexpected error from source $i: $e');
      if (i == downloadSources.length - 1) {
        rethrow;
      }
    }
  }
  
  if (!downloadSuccess) {
    throw 'Failed to download lua file from all sources';
  }

  // 保存游戏信息
  final game = Game(
    id: gameDetails.id.toString(),
    name: gameDetails.name.toString(),
    image: gameDetails.tinyImage.toString(),
    price: gameDetails.price?.priceFinal.toString(),
    files: installedFiles,
  );

  getGameRepo.addGame(game);

  return "success";
}