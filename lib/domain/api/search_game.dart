import 'package:dio/dio.dart';
import 'package:steampass/utils/constants/config.dart';

import '../data/models/steam_search_model.dart';

abstract class SearchGameRepository {
  Future<SteamSearchModel?> searchGame(String value);
}

class SearchGameRepositoryImpl implements SearchGameRepository {
  final Dio _dio;
  SearchGameRepositoryImpl(this._dio);
  
  @override
  Future<SteamSearchModel?> searchGame(String value) async {
    try {
      // 检查输入是否为空
      if (value.trim().isEmpty) {
        throw 'searchTermEmpty';
      }
      
      final response = await _dio.get(
        ConfigConstants.steamApiSearchUrl,
        queryParameters: {
          'cc': 'cn',           // 中文地区
          'l': 'schinese',      // 简体中文语言 - 这是关键修改
          'term': value.trim(), // 去除首尾空格
          'limit': 20,
        },
        options: Options(
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/58.0.3029.110 Safari/537.3',
            'Accept': 'application/json',
            'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
          },
        ),
      );
      
      if (response.statusCode == 200) {
        if (response.data['total'] > 0) {
          print('Search successful: ${response.data['total']} results found for "$value"');
          final basicSearchModel = SteamSearchModel.fromJson(response.data);
          return basicSearchModel;
        } else {
          // 没有搜索结果
          print('No results found for: "$value"');
          throw 'noResultsFound';
        }
      } else {
        print('Unexpected status code: ${response.statusCode}');
        throw 'apiError';
      }
    } on DioException catch (e) {
      print('DioException: ${e.type}');
      print('Error message: ${e.message}');
      print('Response status: ${e.response?.statusCode}');
      print('Response data: ${e.response?.data}');
      
      // 根据错误类型返回相应的错误信息
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        throw 'networkTimeout';
      } else if (e.type == DioExceptionType.connectionError) {
        throw 'networkError';
      } else if (e.response?.statusCode == 429) {
        throw 'rateLimitExceeded';
      } else {
        throw 'searchFailed';
      }
    } catch (e) {
      print('Unexpected error: $e');
      throw 'unknownError';
    }
  }
}