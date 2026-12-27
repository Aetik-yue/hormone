/// 应用级常量与默认节次时间表（示例，可按学校自定义）。
class AppConstants {
  static const appName = 'hormone';

  /// 课程卡片默认主题色（保持历史兼容，渲染层自动柔化适配当前主题）。
  static const int defaultCourseColor = 0xFF5B8DEF;

  /// 默认节次 -> 开始时间（24h），用于时间轴展示。
  static const Map<int, String> sectionStartTimes = {
    1: '08:00',
    2: '08:55',
    3: '10:00',
    4: '10:55',
    5: '14:00',
    6: '14:55',
    7: '16:00',
    8: '16:55',
    9: '19:00',
    10: '19:55',
    11: '20:50',
    12: '21:45',
  };

  /// 一天最多支持 16 节；13-16 节默认不预设时间，可在设置中按学校作息填写。
  static const int maxSections = 16;

  /// 默认每节课时长（分钟）。
  static const int defaultSectionDuration = 45;

  /// 课程卡片可选配色：低饱和莫兰迪矿物与日式手账淡彩，
  /// 在素纸浅色与哑光墨石深色背景下都保持沉静和谐且彼此可辨。
  static const List<int> coursePalette = [
    0xFF5D7B9D, // 雾岚蓝
    0xFF5E8C7A, // 苔藓绿
    0xFFC27A5E, // 赤陶橘
    0xFF837396, // 烟紫
    0xFFB36E7A, // 枯玫瑰
    0xFF568692, // 青黛
    0xFFB69554, // 麦穗黄
    0xFF728E66, // 松叶绿
    0xFF9C7B69, // 胡桃褐
    0xFF6F7B8A, // 石墨青
  ];

  /// 按序取色：导入课表时给相邻课程分配不同的低饱和色。
  static int courseAutoColor(int index) =>
      coursePalette[index % coursePalette.length];
}
