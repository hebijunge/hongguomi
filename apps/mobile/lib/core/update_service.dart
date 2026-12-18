import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'native_bridge.dart';
import 'theme.dart';

class AppUpdateInfo {
  final bool hasUpdate;
  final String versionName;
  final int versionCode;
  final int size;
  final String sha256;
  final String url;
  final String notes;
  final bool force;
  final String kind;
  final int lastFullVersionCode;

  const AppUpdateInfo({
    required this.hasUpdate,
    this.versionName = '',
    this.versionCode = 0,
    this.size = 0,
    this.sha256 = '',
    this.url = '',
    this.notes = '',
    this.force = false,
    this.kind = 'full',
    this.lastFullVersionCode = 0,
  });
}

class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  static const String _baseUrl = 'https://update.pengfei.ink';
  static const String _appId = 'ink.pengfei.lvguo_mobile';
  static const String _channel = 'stable';
  static const MethodChannel _updateEvents = MethodChannel('lvguo_mobile/update_events');
  static final RegExp _sha256Re = RegExp(r'^[0-9a-fA-F]{64}$');

  String appVersionName = '1.0.0';
  int appVersionCode = 1;
  bool _checkedOnLaunch = false;
  Future<String>? _activeDownload;
  int _activeDownloadCode = 0;

  Future<void> loadAppVersion() async {
    final info = await NativeBridge.getAppVersion();
    final name = (info['versionName'] ?? '').toString().trim();
    final code = info['versionCode'];
    if (name.isNotEmpty) appVersionName = name;
    if (code is int && code > 0) appVersionCode = code;
  }

  Future<AppUpdateInfo> checkAppUpdate() async {
    await loadAppVersion();
    final uri = Uri.parse(
      '$_baseUrl/api/v1/check?app=$_appId&versionCode=$appVersionCode&channel=$_channel',
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 12));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) {
        throw Exception('检查更新失败 (HTTP ${resp.statusCode})');
      }
      final data = jsonDecode(body);
      if (data is! Map) throw Exception('更新响应格式异常');
      final hasUpdate = data['update'] == true;
      if (!hasUpdate) return const AppUpdateInfo(hasUpdate: false);
      final versionCode = (data['versionCode'] is num) ? (data['versionCode'] as num).toInt() : 0;
      final size = (data['size'] is num) ? (data['size'] as num).toInt() : 0;
      final sha256 = (data['sha256'] ?? '').toString().trim();
      final url = (data['url'] ?? '').toString().trim();
      final lastFullCode =
          (data['lastFullVersionCode'] is num) ? (data['lastFullVersionCode'] as num).toInt() : 0;
      if (versionCode <= appVersionCode ||
          !url.startsWith('https://') ||
          !_sha256Re.hasMatch(sha256)) {
        return const AppUpdateInfo(hasUpdate: false);
      }
      return AppUpdateInfo(
        hasUpdate: true,
        versionName: (data['versionName'] ?? '').toString(),
        versionCode: versionCode,
        size: size,
        sha256: sha256,
        url: url,
        notes: (data['notes'] ?? '').toString().trim(),
        force: data['force'] == true,
        kind: (data['kind'] ?? 'full').toString(),
        lastFullVersionCode: lastFullCode,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> checkOnLaunch(BuildContext context) async {
    if (_checkedOnLaunch) return;
    _checkedOnLaunch = true;
    try {
      final info = await checkAppUpdate();
      final isQuietSignature = info.kind == 'signature' && info.lastFullVersionCode <= appVersionCode;
      if (!info.hasUpdate || isQuietSignature || !context.mounted) return;
      await showUpdateDialog(context, info);
    } catch (_) {}
  }

  Future<String> downloadApk(
    AppUpdateInfo info, {
    required void Function(double progress) onProgress,
  }) {
    if (_activeDownload != null && _activeDownloadCode == info.versionCode) {
      return _activeDownload!;
    }
    _activeDownloadCode = info.versionCode;
    final fut = _downloadApkImpl(info, onProgress: onProgress);
    _activeDownload = fut;
    fut.whenComplete(() {
      if (identical(_activeDownload, fut)) {
        _activeDownload = null;
        _activeDownloadCode = 0;
      }
    });
    return fut;
  }

  Future<String> _downloadApkImpl(
    AppUpdateInfo info, {
    required void Function(double progress) onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final targetName = 'lvguo_update_${info.versionCode}.apk';
    final file = File('${dir.path}/$targetName');
    final part = File('${dir.path}/$targetName.part');

    // 复用已下载且大小完整的同版本安装包，避免授权返回后重复下载
    if (await file.exists()) {
      final len = await file.length();
      if (len > 0 && (info.size <= 0 || len == info.size)) {
        onProgress(1.0);
        return file.path;
      }
      await file.delete();
    }

    // 清理旧版本残留包
    try {
      await for (final entity in dir.list()) {
        final name = entity.uri.pathSegments.isNotEmpty ? entity.uri.pathSegments.last : '';
        if (name.startsWith('lvguo_update') &&
            name != targetName &&
            name != '$targetName.part') {
          await entity.delete();
        }
      }
    } catch (_) {}

    Object? lastErr;
    for (int attempt = 0; attempt < 3; attempt++) {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
      try {
        int have = await part.exists() ? await part.length() : 0;
        if (info.size > 0 && have == info.size) {
          await part.rename(file.path);
          onProgress(1.0);
          return file.path;
        }
        if (info.size > 0 && have > info.size) {
          await part.delete();
          have = 0;
        }
        final req = await client.getUrl(Uri.parse(info.url));
        if (have > 0) {
          req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
        }
        final resp = await req.close().timeout(const Duration(seconds: 20));
        if (resp.statusCode == 416) {
          if (await part.exists()) await part.delete();
          throw Exception('断点续传范围无效 (416)');
        }
        if (resp.statusCode != 200 && resp.statusCode != 206) {
          throw Exception('下载失败 (HTTP ${resp.statusCode})');
        }
        final bool resume = resp.statusCode == 206 && have > 0;
        if (resume) {
          final cr = resp.headers.value(HttpHeaders.contentRangeHeader) ?? '';
          if (!cr.startsWith('bytes $have-')) {
            if (await part.exists()) await part.delete();
            throw Exception('断点续传范围不匹配');
          }
        } else if (await part.exists()) {
          await part.delete();
          have = 0;
        }
        final int total = info.size > 0
            ? info.size
            : (resp.contentLength > 0 ? have + resp.contentLength : -1);
        int received = have;
        if (total > 0 && received > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
        final sink = part.openWrite(mode: resume ? FileMode.append : FileMode.write);
        try {
          await for (final chunk in resp.timeout(const Duration(seconds: 20))) {
            sink.add(chunk);
            received += chunk.length;
            if (total > 0) {
              onProgress((received / total).clamp(0.0, 1.0));
            }
          }
        } finally {
          await sink.close();
        }
        final finalLen = await part.length();
        if (finalLen <= 0 || (info.size > 0 && finalLen > info.size)) {
          await part.delete();
          throw Exception('安装包下载异常');
        }
        if (info.size > 0 && finalLen < info.size) {
          // 保留未下完的 .part 以便下一次重试通过 Range 断点续传
          throw Exception('安装包下载中断，正在重试');
        }
        await part.rename(file.path);
        onProgress(1.0);
        return file.path;
      } catch (e) {
        lastErr = e;
        if (attempt < 2) {
          await Future.delayed(Duration(milliseconds: 1500 * (attempt + 1)));
        }
      } finally {
        client.close(force: true);
      }
    }
    throw Exception(lastErr?.toString().replaceFirst('Exception: ', '') ?? '下载失败，请稍后重试');
  }

  Future<void> showUpdateDialog(BuildContext context, AppUpdateInfo info) async {
    final c = LvguoColors.of(context);
    double progress = 0;
    bool downloading = false;
    String? errorText;

    String fmtSize(int bytes) {
      if (bytes <= 0) return '';
      final mb = bytes / (1024 * 1024);
      return '${mb.toStringAsFixed(1)} MB';
    }

    void Function(void Function())? dialogSetState;
    BuildContext? dialogCtx;
    if (Platform.isAndroid) {
      _updateEvents.setMethodCallHandler((call) async {
        if (call.method == 'onInstallResult' && call.arguments is Map) {
          final res = Map<String, dynamic>.from(call.arguments as Map);
          final dCtx = dialogCtx;
          final setDlg = dialogSetState;
          if (dCtx == null || !dCtx.mounted || setDlg == null) return;
          if (res['deferred'] == true) {
            setDlg(() {
              downloading = false;
              errorText = '下载完成，返回应用后将自动继续安装';
            });
          } else if (res['ok'] == true) {
            if (!info.force) {
              Navigator.pop(dCtx);
            } else {
              setDlg(() {
                downloading = false;
                errorText = null;
              });
            }
          } else if (res['needPermission'] == true) {
            setDlg(() {
              downloading = false;
              errorText = (res['error'] ?? '请在系统设置中允许安装未知来源应用，返回后将自动继续（或再次点击立即更新）').toString();
            });
          } else {
            setDlg(() {
              downloading = false;
              errorText = (res['error'] ?? '无法调起安装器').toString();
            });
          }
        }
      });
    }

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !info.force,
        barrierColor: Colors.black.withValues(alpha: c.isDark ? 0.56 : 0.34),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) {
            dialogCtx = ctx;
            dialogSetState = setDlg;
            return PopScope(
          canPop: !info.force && !downloading,
          child: Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(horizontal: 30),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
              decoration: BoxDecoration(
                color: c.isDark ? const Color(0xF01C2128) : const Color(0xF6FFFFFF),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: c.isDark
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.black.withValues(alpha: 0.06),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: c.isDark ? 0.45 : 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset('assets/images/logo.png', width: 32, height: 32, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '发现新版本 v${info.versionName}',
                              style: TextStyle(color: c.t1, fontSize: 16.5, fontWeight: FontWeight.w800),
                            ),
                            if (info.size > 0)
                              Text(
                                '安装包大小 ${fmtSize(info.size)}',
                                style: TextStyle(color: c.t3, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (info.notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 160),
                      child: SingleChildScrollView(
                        child: Text(
                          info.notes,
                          style: TextStyle(color: c.t2, fontSize: 13.5, height: 1.5),
                        ),
                      ),
                    ),
                  ],
                  if (downloading) ...[
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress > 0 ? progress : null,
                        minHeight: 6,
                        color: c.accent,
                        backgroundColor: c.fill2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      progress > 0 ? '正在下载 ${(progress * 100).round()}%...' : '正在连接更新服务...',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.t2, fontSize: 12),
                    ),
                  ],
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.danger, fontSize: 12.5),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (!info.force && !downloading) ...[
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => Navigator.pop(ctx),
                            child: Container(
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: c.isDark
                                    ? Colors.white.withValues(alpha: 0.10)
                                    : Colors.black.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: Text('暂不更新', style: TextStyle(color: c.t2, fontSize: 14.5, fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: downloading
                              ? null
                              : () async {
                                  if (!Platform.isAndroid) {
                                    if (info.url.isNotEmpty) {
                                      await launchUrl(Uri.parse(info.url), mode: LaunchMode.externalApplication);
                                    }
                                    if (ctx.mounted && !info.force) Navigator.pop(ctx);
                                    return;
                                  }
                                  setDlg(() {
                                    downloading = true;
                                    progress = 0;
                                    errorText = null;
                                  });
                                  try {
                                    final path = await downloadApk(
                                      info,
                                      onProgress: (p) {
                                        if (ctx.mounted) setDlg(() => progress = p);
                                      },
                                    );
                                    final res = await NativeBridge.installApk(
                                      path,
                                      sha256: info.sha256,
                                    );
                                    if (!ctx.mounted) return;
                                    if (res['deferred'] == true) {
                                      setDlg(() {
                                        downloading = false;
                                        errorText = '下载完成，返回应用后将自动继续安装';
                                      });
                                    } else if (res['ok'] == true) {
                                      if (!info.force) {
                                        Navigator.pop(ctx);
                                      } else {
                                        setDlg(() {
                                          downloading = false;
                                          errorText = null;
                                        });
                                      }
                                    } else if (res['needPermission'] == true) {
                                      setDlg(() {
                                        downloading = false;
                                        errorText = '请在系统设置中允许安装未知来源应用，返回后将自动继续（或再次点击立即更新）';
                                      });
                                    } else {
                                      setDlg(() {
                                        downloading = false;
                                        errorText = (res['error'] ?? '无法调起安装器').toString();
                                      });
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      setDlg(() {
                                        downloading = false;
                                        errorText = e.toString().replaceFirst('Exception: ', '');
                                      });
                                    }
                                  }
                                },
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: downloading ? c.accent.withValues(alpha: 0.55) : c.accent,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Text(
                              downloading ? '下载中...' : '立即更新',
                              style: TextStyle(
                                color: c.accentInk,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
          },
        ),
      );
    } finally {
      dialogCtx = null;
      dialogSetState = null;
      if (Platform.isAndroid) {
        _updateEvents.setMethodCallHandler(null);
      }
    }
  }
}
