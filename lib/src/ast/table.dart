// 表格（SPEC §5.4(1)）。
//
// Markdown 表格表达不了 colspan/rowspan，但**丢结构比丢内容更可怕**，所以这里
// 如实保存跨度，由 emitter 按矩阵展开，并把 `TableNode.isLossy` 交给 UI 提示
// 「已简化，可查看原始表格」。类名带 `Node` 后缀是为了不和 Flutter 的
// `TableRow` / `TableCell` widget 撞名（app 层会同时 import 两边）。
//
// 必须是 `nodes.dart` 的 part：`AstNode` / `BlockNode` 是 sealed，只能在同一个库
// 里被继承。
part of 'nodes.dart';

final class TableCellNode extends AstNode {
  const TableCellNode({
    required this.inlines,
    this.colspan = 1,
    this.rowspan = 1,
    this.isHeader = false,
    this.borders,
  });

  final List<InlineNode> inlines;
  final int colspan;
  final int rowspan;
  final bool isHeader;

  /// 这一格**画出来的边**（`t` 上 / `b` 下 / `l` 左 / `r` 右，`-` = 一条都没有）；`null` =
  /// 不知道（不是 Word / WPS 来源，调用方按默认的网格画）。只有 Office 来源会填：它的表格
  /// 边框写在每个单元格的 CSS 上，且排版表常把边框设成白色（看不见），净化会丢掉样式，
  /// 不先记下来，导出时封面那种无边框的排版表就只能画成满是网格线的数据表。
  final String? borders;
}

final class TableRowNode extends AstNode {
  const TableRowNode(this.cells);

  final List<TableCellNode> cells;
}

/// 网格中的一个格位。[isOrigin] false 表示它是被合并覆盖的延续格位，
/// emitter 据此决定补空还是输出内容。
final class TableGridSlot {
  const TableGridSlot({required this.cell, required this.isOrigin});

  final TableCellNode cell;
  final bool isOrigin;
}

final class TableNode extends BlockNode {
  const TableNode({required this.rows, this.headerRowCount = 1, this.rawHtml});

  final List<TableRowNode> rows;

  /// 表头行数。0 表示没有表头（Markdown 仍需一行分隔线，emitter 会补空表头）。
  final int headerRowCount;

  /// 原始 HTML 片段，供「以原始表格查看」用（SPEC §5.4(1)）。
  final String? rawHtml;

  /// 含合并单元格即为有损。
  bool get isLossy =>
      rows.any((r) => r.cells.any((c) => c.colspan > 1 || c.rowspan > 1));

  /// 按 HTML 的格位分配算法展开成矩阵。
  ///
  /// 逐行推进，用 [pending] 记住还在往下延续的 rowspan：这是 HTML 表格模型的
  /// 标准做法，自己按「每行 cells 数」推列数会在 rowspan 出现时立刻错位。
  List<List<TableGridSlot>> toGrid() {
    final grid = <List<TableGridSlot?>>[];
    // 列 -> (剩余行数, origin cell)
    final pending = <int, ({int rows, TableCellNode cell})>{};

    for (var r = 0; r < rows.length; r++) {
      final line = <TableGridSlot?>[];
      grid.add(line);

      void place(int col, TableGridSlot slot) {
        while (line.length <= col) {
          line.add(null);
        }
        line[col] = slot;
      }

      // 先落上一行延续下来的格位，再填本行自己的 cell。
      final carried = <int>[];
      for (final entry in pending.entries) {
        place(entry.key, TableGridSlot(cell: entry.value.cell, isOrigin: false));
        carried.add(entry.key);
      }

      var col = 0;
      for (final cell in rows[r].cells) {
        while (col < line.length && line[col] != null) {
          col++;
        }
        for (var i = 0; i < cell.colspan; i++) {
          place(col + i, TableGridSlot(cell: cell, isOrigin: i == 0));
          if (cell.rowspan > 1) {
            pending[col + i] = (rows: cell.rowspan - 1, cell: cell);
          }
        }
        col += cell.colspan;
      }

      for (final key in carried) {
        final left = pending[key]!;
        if (left.rows <= 1) {
          pending.remove(key);
        } else {
          pending[key] = (rows: left.rows - 1, cell: left.cell);
        }
      }
    }

    final width = grid.fold<int>(0, (max, line) => line.length > max ? line.length : max);
    return grid
        .map((line) => List<TableGridSlot>.generate(
              width,
              (i) => i < line.length && line[i] != null
                  ? line[i]!
                  : const TableGridSlot(
                      cell: TableCellNode(inlines: []), isOrigin: true),
            ))
        .toList();
  }
}
