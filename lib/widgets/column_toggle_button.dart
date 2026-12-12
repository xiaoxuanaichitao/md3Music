import 'package:material_ui/material_ui.dart';

import '../core/utils/app_haptics.dart';

/// 单列 / 双列切换按钮。各页面通过 [onToggle] 独立保存显示偏好。
class ColumnToggleButton extends StatelessWidget {
  const ColumnToggleButton({
    super.key,
    required this.twoColumn,
    required this.onToggle,
  });

  final bool twoColumn;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: twoColumn ? '切换为单列显示' : '切换为双列显示',
      icon: Icon(
        twoColumn ? Icons.view_stream_outlined : Icons.grid_view_outlined,
        size: 21,
      ),
      onPressed: () {
        AppHaptics.lightImpact(HapticCategory.control);
        onToggle();
      },
    );
  }
}
