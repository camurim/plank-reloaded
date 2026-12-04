//
// Copyright (C) 2026 Plank Reloaded Developers
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

using Plank;

namespace Docky {
  public class RAMMonitorDockItem : DockletItem {
    private const uint UPDATE_INTERVAL = 1; // seconds
    private const double MEM_THRESHOLD = 0.005;
    private const string PROC_MEMINFO_PATH = "/proc/meminfo";

    private uint timer_id = 0;

    private uint64 mem_total_kb = 0;
    private uint64 mem_used_kb = 0;
    private uint64 mem_avail_kb = 0;
    private uint64 swap_total_kb = 0;
    private uint64 swap_used_kb = 0;

    private double memory_utilization = 0.0;
    private double last_drawn_utilization = -1.0;
    private int last_drawn_percent = -1;

    public RAMMonitorDockItem.with_dockitem_file (GLib.File file) {
      GLib.Object (Prefs: new DockItemPreferences.with_file (file));
    }

    construct {
      notify["Container"].connect (handle_container_changed);

      start_monitor ();
    }

    ~RAMMonitorDockItem () {
      remove_timer ();
    }

    private void handle_container_changed () {
      if (Container == null) {
        removed_from_dock ();
      }
    }

    // The repeating timer holds a reference to this item, so it must be
    // removed when the item leaves its dock or the item can never finalize
    private void removed_from_dock () {
      remove_timer ();
    }

    private void remove_timer () {
      if (timer_id > 0) {
        GLib.Source.remove (timer_id);
        timer_id = 0;
      }
    }

    private void start_monitor () {
      update_stats ();
      timer_id = Timeout.add_seconds (UPDATE_INTERVAL, () => {
        update_stats ();
        return true;
      });
    }

    private void update_stats () {
      if (!read_memory_stats ())
        return;

      update_display ();
    }

    private bool read_memory_stats () {
      var stream = FileStream.open (PROC_MEMINFO_PATH, "r");
      if (stream == null)
        return false;

      uint64 total = 0;
      uint64 free = 0;
      uint64 available = 0;
      uint64 buffers = 0;
      uint64 cached = 0;
      uint64 swap_total = 0;
      uint64 swap_free = 0;
      bool has_available = false;

      string? line;
      while ((line = stream.read_line ()) != null) {
        if (line.has_prefix ("MemTotal:")) {
          total = parse_meminfo_kb (line);
        } else if (line.has_prefix ("MemFree:")) {
          free = parse_meminfo_kb (line);
        } else if (line.has_prefix ("MemAvailable:")) {
          available = parse_meminfo_kb (line);
          has_available = true;
        } else if (line.has_prefix ("Buffers:")) {
          buffers = parse_meminfo_kb (line);
        } else if (line.has_prefix ("Cached:")) {
          cached = parse_meminfo_kb (line);
        } else if (line.has_prefix ("SwapTotal:")) {
          swap_total = parse_meminfo_kb (line);
        } else if (line.has_prefix ("SwapFree:")) {
          swap_free = parse_meminfo_kb (line);
        }
      }

      if (total == 0)
        return false;

      if (!has_available) {
        available = free + buffers + cached;
        if (available > total)
          available = total;
      }

      mem_total_kb = total;
      mem_avail_kb = available > total ? total : available;
      mem_used_kb = total - mem_avail_kb;
      swap_total_kb = swap_total;
      swap_used_kb = swap_total > swap_free ? (swap_total - swap_free) : 0;

      memory_utilization = ((double) mem_used_kb / (double) mem_total_kb).clamp (0.0, 1.0);
      return true;
    }

    private static uint64 parse_meminfo_kb (string line) {
      int colon = line.index_of_char (':');
      if (colon < 0)
        return 0;

      string rest = line.substring (colon + 1).strip ();
      uint64 val = 0;
      rest.scanf ("%llu", out val);
      return val;
    }

    private static string format_kb (uint64 kb) {
      double mib = (double) kb / 1024.0;
      if (mib >= 1024.0) {
        return "%.1f GiB".printf (mib / 1024.0);
      }
      return "%.0f MiB".printf (mib);
    }

    private void update_display () {
      int percent = (int) Math.round (memory_utilization * 100.0);

      var tooltip = _("RAM: %s / %s (%d%%) | Free: %s").printf (
        format_kb (mem_used_kb),
        format_kb (mem_total_kb),
        percent,
        format_kb (mem_avail_kb)
      );

      if (swap_total_kb > 0 && swap_used_kb > 0) {
        tooltip += _(" | Swap: %s").printf (format_kb (swap_used_kb));
      }

      Text = tooltip;

      if (percent != last_drawn_percent
          || Math.fabs (last_drawn_utilization - memory_utilization) >= MEM_THRESHOLD) {
        last_drawn_utilization = memory_utilization;
        last_drawn_percent = percent;
        reset_icon_buffer ();
      }
    }

    private static void get_usage_color (double usage, out double r, out double g, out double b) {
      double u = usage.clamp (0.0, 1.0);

      if (u <= 0.5) {
        // Green (#2ecc71) -> Amber (#f1c40f)
        double t = u / 0.5;
        r = 0.18 + (0.95 - 0.18) * t;
        g = 0.80 + (0.77 - 0.80) * t;
        b = 0.44 + (0.06 - 0.44) * t;
      } else if (u <= 0.8) {
        // Amber (#f1c40f) -> Orange (#e67e22)
        double t = (u - 0.5) / 0.3;
        r = 0.95 + (0.90 - 0.95) * t;
        g = 0.77 + (0.49 - 0.77) * t;
        b = 0.06 + (0.13 - 0.06) * t;
      } else {
        // Orange (#e67e22) -> Red (#e74c3c)
        double t = (u - 0.8) / 0.2;
        r = 0.90 + (0.91 - 0.90) * t;
        g = 0.49 + (0.30 - 0.49) * t;
        b = 0.13 + (0.24 - 0.13) * t;
      }
    }

    protected override void draw_icon (Surface surface) {
      var size = int.max (surface.Width, surface.Height);
      unowned Cairo.Context cr = surface.Context;

      double center = size / 2.0;
      double outer_radius = size * 0.46;
      double ring_width = double.max (2.0, size * 0.12);
      double ring_radius = outer_radius - ring_width * 0.65;

      // Dark translucent circular backing for contrast on any wallpaper/theme
      cr.save ();
      cr.arc (center, center, outer_radius, 0.0, 2.0 * Math.PI);
      cr.set_source_rgba (0.09, 0.10, 0.13, 0.86);
      cr.fill_preserve ();
      cr.set_line_width (double.max (1.0, size * 0.018));
      cr.set_source_rgba (1.0, 1.0, 1.0, 0.16);
      cr.stroke ();
      cr.restore ();

      // Background track ring (available RAM)
      cr.save ();
      cr.set_line_width (ring_width);
      cr.arc (center, center, ring_radius, 0.0, 2.0 * Math.PI);
      cr.set_source_rgba (1.0, 1.0, 1.0, 0.16);
      cr.stroke ();
      cr.restore ();

      // Active usage arc (used RAM), starting at 12 o'clock clockwise
      double r, g, b;
      get_usage_color (memory_utilization, out r, out g, out b);

      if (memory_utilization > 0.005) {
        cr.save ();
        cr.set_line_width (ring_width);
        cr.set_line_cap (memory_utilization >= 0.995 ? Cairo.LineCap.BUTT : Cairo.LineCap.ROUND);
        double start_angle = -Math.PI / 2.0;
        double end_angle = start_angle + 2.0 * Math.PI * memory_utilization;
        cr.arc (center, center, ring_radius, start_angle, end_angle);
        cr.set_source_rgba (r, g, b, 0.95);
        cr.stroke ();
        cr.restore ();
      }

      // Centered percentage label + subtle "RAM" caption
      int percent = (int) Math.round (memory_utilization * 100.0);
      string pct_text = "%d%%".printf (percent);

      cr.save ();
      cr.select_font_face ("Sans", Cairo.FontSlant.NORMAL, Cairo.FontWeight.BOLD);
      cr.set_font_size (size * (percent >= 100 ? 0.21 : 0.24));

      Cairo.TextExtents ext;
      cr.text_extents (pct_text, out ext);
      double pct_x = center - (ext.width / 2.0 + ext.x_bearing);
      double pct_y = center - (ext.height / 2.0 + ext.y_bearing) - size * 0.04;

      cr.set_source_rgba (1.0, 1.0, 1.0, 0.96);
      cr.move_to (pct_x, pct_y);
      cr.show_text (pct_text);

      // Subtle "RAM" label below the percentage
      string sub_text = "RAM";
      cr.select_font_face ("Sans", Cairo.FontSlant.NORMAL, Cairo.FontWeight.BOLD);
      cr.set_font_size (size * 0.125);
      cr.text_extents (sub_text, out ext);
      double sub_x = center - (ext.width / 2.0 + ext.x_bearing);
      double sub_y = center - (ext.height / 2.0 + ext.y_bearing) + size * 0.16;

      cr.set_source_rgba (1.0, 1.0, 1.0, 0.65);
      cr.move_to (sub_x, sub_y);
      cr.show_text (sub_text);
      cr.restore ();
    }
  }
}
