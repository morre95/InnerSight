import 'package:flutter/foundation.dart';

/// Android release bundles are distributed through Google Play.
const isPlayBuild = kReleaseMode && !kIsWeb;
