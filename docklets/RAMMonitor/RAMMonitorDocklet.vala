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

public static void docklet_init (Plank.DockletManager manager) {
  manager.register_docklet (typeof (Docky.RAMMonitorDocklet));
}

namespace Docky {
  public class RAMMonitorDocklet : Object, Plank.Docklet {
    private const string ID = "rammonitor";
    private const string ICON = "media-memory;;memory;;ram-symbolic;;gnome-system-monitor;;utilities-system-monitor";

    public unowned string get_id () { return ID; }

    public unowned string get_name () { return _("RAM Monitor"); }

    public unowned string get_description () {
      return _("Displays RAM usage as a circular gauge.");
    }

    public unowned string get_icon () { return ICON; }

    public bool is_supported () {
      return FileUtils.test ("/proc/meminfo", FileTest.EXISTS);
    }

    public Plank.DockElement make_element (string launcher, GLib.File file) {
      return new RAMMonitorDockItem.with_dockitem_file (file);
    }
  }
}
