using System;
using System.IO;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;

// The FSO engine a Fate of the Galaxy install runs on. Shared by Setup and the bridge;
// The installer (Installer.cs) records the stick numbering it found in engine-axes.txt.
//
// 1. The "FSO 26.0.1-SDL3" package (FSO_2601SDL3-1.0.0) when present: FotG 1.1.0 shipped with
//    it, and Flight Control was first tested on it.
// 2. Otherwise the engine FotG's own manifest depends on (FotG 1.1.1 and 1.1.2: FSO 26.0.1,
//    folder FSO-26.0.1), or the newest FSO-* folder. Knossos installs one build per CPU
//    (SSE2, AVX, AVX2); the fastest one this CPU runs is used.
// The engine's SDL library decides how sticks are numbered, so Sdl3 is reported too.
sealed class EngineInfo {
    public string Folder;   // engine package folder
    public string Exe;      // full path of fs2_open_*.exe
    public bool Sdl3;       // SDL3.dll beside the exe (else SDL2.dll)
    public string Label;    // for messages, e.g. "FSO 26.0.1 (SDL2, AVX)"
}

// Where a Knossos game lives. Portable Knossos keeps everything under <folder>\kn_portable. A full (installed)
// Knossos keeps the library in a folder of its own (by default Documents\Freespace2-mods), with the mods and the
// engine builds directly inside it, and the pilots and settings under %APPDATA%\HardLightProductions\FreeSpaceOpen.
// "root" is the folder the player chooses: the one that holds kn_portable, or the library folder itself.
static class GameLayout {
    internal static bool Portable(string root) { return Directory.Exists(Path.Combine(root, "kn_portable")); }
    internal static bool LooksLikeLibrary(string folder) {
        try {
            return Directory.Exists(Path.Combine(folder, "bin"))
                || Directory.Exists(Path.Combine(folder, "FotG_R")) || Directory.Exists(Path.Combine(folder, "FotG_2"));
        } catch { return false; }
    }
    // A folder Setup can work with: a portable Knossos folder or a Knossos library.
    internal static bool Valid(string root) { return Portable(root) || LooksLikeLibrary(root); }
    // The library relative to root ("" when root is the library itself).
    internal static string LibraryRel(string root) {
        return Portable(root) || !LooksLikeLibrary(root) ? @"kn_portable\Library" : "";
    }
    internal static string Library(string root) { string rel = LibraryRel(root); return rel.Length == 0 ? root : Path.Combine(root, rel); }
    // A path inside the library, relative to root, for -mod arguments.
    internal static string Rel(string root, string insideLibrary) {
        string rel = LibraryRel(root); return rel.Length == 0 ? insideLibrary : rel + @"\" + insideLibrary;
    }
    // The FSO preferences folder (the one that holds data\players): inside kn_portable, or in %APPDATA% for a full Knossos.
    internal static string Prefs(string root) {
        if (Portable(root) || !LooksLikeLibrary(root)) return Path.Combine(root, "kn_portable", "HardLightProductions", "FreeSpaceOpen");
        // FSO_PREFERENCES_PATH is the engine's own override for this folder; honour it when it is set.
        string custom = Environment.GetEnvironmentVariable("FSO_PREFERENCES_PATH");
        if (!String.IsNullOrEmpty(custom)) return custom;
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "HardLightProductions", "FreeSpaceOpen");
    }
    // The library folder a full Knossos.NET has saved in its settings, or "".
    internal static string KnossosLibrary() {
        try {
            string data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "KnossosNET");
            string file = Path.Combine(data, "settings.json");
            if (!File.Exists(file) && Directory.Exists(data))
                foreach (string sub in Directory.GetDirectories(data))   // a custom launcher keeps it in a folder named for its mod
                    if (File.Exists(Path.Combine(sub, "settings.json"))) { file = Path.Combine(sub, "settings.json"); break; }
            if (!File.Exists(file)) return "";
            string text = File.ReadAllText(file);
            int key = text.IndexOf("\"base_path\"", StringComparison.Ordinal);
            if (key < 0) return "";
            int at = text.IndexOf(':', key) + 1;
            while (at > 0 && at < text.Length && Char.IsWhiteSpace(text[at])) at++;
            if (at <= 0 || at >= text.Length || text[at] != '"') return "";
            var sb = new System.Text.StringBuilder();
            for (int i = at + 1; i < text.Length && text[i] != '"'; i++) {
                if (text[i] == '\\' && i + 1 < text.Length) i++;
                sb.Append(text[i]);
            }
            return sb.ToString();
        } catch { return ""; }
    }
    // Why a folder was refused, in the player's words.
    internal static string WhatIsWrong(string root) {
        bool knossosApp = File.Exists(Path.Combine(root, "Knossos.NET.exe")) || File.Exists(Path.Combine(root, "Knossos.NET"));
        string saved = KnossosLibrary();
        return (knossosApp ? "This looks like the Knossos app folder, not the game library. " : "This folder has no kn_portable folder and does not look like a Knossos library. ")
            + "Choose the folder that holds the Fate of the Galaxy mod folders (FotG_R or FotG_2) and bin: the folder that contains kn_portable (portable Knossos), "
            + "or your Knossos library folder (in Knossos, Settings shows it; the default is Documents\\Freespace2-mods)."
            + (saved.Length > 0 ? " Knossos reports your library as " + saved + "." : "");
    }
}

// A vanilla Knossos has no way to create the MyMod that Flight Control installs into (only the Fate of the Galaxy 2
// launcher makes one). Setup creates the same minimal private mod: a mod.json that depends on FotG_2 and the SDL3
// engine, and an empty core package folder. Knossos lists it as a private mod; nothing of the game itself is touched.
// Fate of the Galaxy 2 releases. The game updates in place (2.0.2 became 2.0.3), so folders are found by what is installed
// instead of by one hard-coded name.
// HOTAS is an experimental option chosen in Setup, off unless the player turns it on. The choice is a small file beside the
// pilots. With no file yet, an install that already has a HOTAS profile (the earlier HOTAS download) counts as on.
static class HotasOption {
    public const string FileName = "fotg-hotas-enabled.txt";
    static string Players(string prefsData) { return Path.Combine(prefsData, "players"); }
    public static bool Enabled(string prefsData) {
        try {
            string players = Players(prefsData), choice = Path.Combine(players, FileName);
            if (File.Exists(choice)) return File.ReadAllText(choice).Trim() == "1";
            return File.Exists(Path.Combine(players, "fotg-hotas-profile.hotas")) || Applied(prefsData);
        } catch (IOException) { return false; } catch (UnauthorizedAccessException) { return false; } catch (ArgumentException) { return false; }
    }
    // HOTAS bindings are on the pilot now; only the Console's "Gamepad mode" can take them off again.
    public static bool Applied(string prefsData) {
        string players = Players(prefsData);
        return File.Exists(Path.Combine(players, "fotg-hotas-virtual.map")) || File.Exists(Path.Combine(players, "fotg-hotas-state.hotas"));
    }
    public static void Save(string prefsData, bool enabled) {
        Directory.CreateDirectory(Players(prefsData));
        File.WriteAllText(Path.Combine(Players(prefsData), FileName), enabled ? "1" : "0");
    }
}

static class FotG2 {
    internal static readonly string[] Supported = { "2.0.6", "2.0.5", "2.0.4", "2.0.3", "2.0.2" };   // newest first

    internal static bool IsFotG2(string version) { return version != null && version.StartsWith("2.", StringComparison.Ordinal); }
    internal static string Folder(string root, string version) { return Path.Combine(GameLayout.Library(root), "FotG_2", "FotG_2-" + version); }
    internal static string Manifest(string root, string version) { return Path.Combine(Folder(root, version), "mod.json"); }

    // Every installed FotG 2 release (a folder with mod.json), newest first.
    internal static string[] Installed(string root) {
        try {
            string library = Path.Combine(GameLayout.Library(root), "FotG_2");
            if (!Directory.Exists(library)) return new string[0];
            Version parsed;
            return Directory.GetDirectories(library, "FotG_2-*")
                .Select(d => Path.GetFileName(d).Substring("FotG_2-".Length))
                .Where(v => Version.TryParse(v, out parsed) && File.Exists(Manifest(root, v)))
                .OrderByDescending(v => new Version(v)).ToArray();
        } catch { return new string[0]; }
    }
    // The newest installed release this build supports, or null.
    internal static string SupportedInstalled(string root) { return Installed(root).FirstOrDefault(v => Supported.Contains(v)); }
    // The newest installed release, supported or not.
    internal static string Newest(string root) { return Installed(root).FirstOrDefault(); }
    internal static string SupportedText() { return String.Join(", ", Supported.Reverse()); }

    // The game's own default control table for a release (Knossos installs either one folder per package or one merged folder).
    internal static string StockTable(string root, string release) {
        string folder = Folder(root, release);
        string packaged = Path.Combine(folder, "FG_Core", "data", "tables", "Controlconfigdefaults.tbl");
        return File.Exists(packaged) ? packaged : Path.Combine(folder, "data", "tables", "Controlconfigdefaults.tbl");
    }
    // SHA-256 of the default control table shipped by every release checked so far (2.0.2 to 2.0.6 are byte-identical).
    internal static readonly string[] KnownTableHashes = { "24a401c05a49d47f50d6afc079250240af252ef59610d7178895a27ef1328753" };
    // A release this build was not tested with, but whose engine and default controls are exactly those of the tested ones.
    internal static bool MatchesKnown(string root, string release, string[] tableHashes) {
        try {
            string manifest = Manifest(root, release), table = StockTable(root, release);
            if (!File.Exists(manifest) || !File.Exists(table)) return false;
            if ((GameInstall.Fotg2EngineVersion(manifest) ?? GameInstall.Fotg2DefaultEngine) != GameInstall.Fotg2DefaultEngine) return false;
            using (var sha = System.Security.Cryptography.SHA256.Create())
                return tableHashes.Contains(BitConverter.ToString(sha.ComputeHash(File.ReadAllBytes(table))).Replace("-", "").ToLowerInvariant());
        } catch { return false; }
    }

    // Setup records the release it installed against (also one the player chose to start anyway), so Hangar Bay keeps starting it.
    internal static string RecordPath(string root) { return Path.Combine(root, "Flight Control Console", "fotg2-release.txt"); }
    internal static string Recorded(string root) {
        try { return File.Exists(RecordPath(root)) ? File.ReadAllText(RecordPath(root)).Trim() : null; } catch { return null; }
    }
    internal static void Record(string root, string release) {
        try { Directory.CreateDirectory(Path.GetDirectoryName(RecordPath(root))); File.WriteAllText(RecordPath(root), release); } catch { }
    }
    internal static bool Validated(string root, string version, string[] tableHashes) {
        return version != null && (Supported.Contains(version) || version == Recorded(root) || MatchesKnown(root, version, tableHashes));
    }
    internal static bool Validated(string root, string version) { return Validated(root, version, KnownTableHashes); }
    // The release Hangar Bay starts: the newest installed one that is validated. unverified is set when a newer release is
    // installed that is not, so the player is asked instead of it being started or refused without a word. The result is
    // null when nothing validated is installed.
    internal static string Launchable(string root, out string unverified, string[] tableHashes) {
        unverified = null;
        string[] installed = Installed(root);
        string chosen = installed.FirstOrDefault(v => Validated(root, v, tableHashes));
        if (installed.Length > 0 && installed[0] != chosen) unverified = installed[0];
        return chosen;
    }
    internal static string Launchable(string root, out string unverified) { return Launchable(root, out unverified, KnownTableHashes); }
}

static class MyModTemplate {
    const string Json = @"{
  ""mod_source"": ""nebula"",
  ""installed"": true,
  ""id"": ""MyMod"",
  ""title"": ""MyMod"",
  ""type"": ""mod"",
  ""parent"": ""FotG_2"",
  ""version"": ""1.0.0"",
  ""private"": true,
  ""stability"": null,
  ""description"": """",
  ""notes"": """",
  ""logo"": null,
  ""tile"": null,
  ""banner"": null,
  ""release_thread"": null,
  ""videos"": [],
  ""screenshots"": [],
  ""attachments"": [],
  ""first_release"": null,
  ""last_update"": null,
  ""cmdline"": """",
  ""mod_flag"": [
    ""MyMod"",
    ""FotG_2""
  ],
  ""dev_mode"": true,
  ""custom_build"": null,
  ""owners"": null,
  ""packages"": [
    {
      ""name"": ""core"",
      ""notes"": """",
      ""status"": ""required"",
      ""dependencies"": [
        {
          ""id"": ""FotG_2"",
          ""version"": "">=2.0.2"",
          ""packages"": []
        },
        {
          ""id"": ""FSO_2601SDL3"",
          ""version"": "">=26.0.1-1"",
          ""packages"": []
        }
      ],
      ""environment"": null,
      ""folder"": ""core"",
      ""is_vp"": false,
      ""files"": [],
      ""filelist"": [],
      ""executables"": [],
      ""check_notes"": null,
      ""isEnabled"": true
    }
  ]
}";

    internal static bool HasFotG2(string root) {
        return FotG2.Installed(root).Length > 0;
    }

    // Creates MyMod 1.0.0 when FotG 2.0.2 is installed and no MyMod exists. Returns true when it was created.
    internal static bool Ensure(string root, Action<string> log) {
        if (GameInstall.HasMyMod(root) || !HasFotG2(root)) return false;
        string mod = Path.Combine(GameLayout.Library(root), "FotG_2", "MyMod-1.0.0");
        Directory.CreateDirectory(Path.Combine(mod, "core", "data"));
        File.WriteAllText(Path.Combine(mod, "mod.json"), Json.Replace("\r\n", "\n").Replace("\n", "\r\n"), new System.Text.UTF8Encoding(false));
        log("Created MyMod 1.0.0 for Fate of the Galaxy 2 in your library (Knossos lists it as a private mod).");
        return true;
    }
}

static class GameInstall {
    const string Sdl3Package = "FSO_2601SDL3-1.0.0";
    [DllImport("kernel32.dll")] static extern bool IsProcessorFeaturePresent(uint feature);
    const uint PF_AVX = 39, PF_AVX2 = 40;
    static bool Has(uint feature) { try { return IsProcessorFeaturePresent(feature); } catch { return false; } }

    static string Bin(string root) { return Path.Combine(GameLayout.Library(root), "bin"); }

    internal static string MyModCore(string root) {
        return Path.Combine(GameLayout.Library(root), "FotG_2", "MyMod-1.0.0", "core");
    }

    internal static bool HasMyMod(string root) {
        return File.Exists(Path.Combine(MyModCore(root), "..", "mod.json"));
    }

    // FSO version FotG's manifest depends on, or null.
    static string DependencyVersion(string manifest) {
        try {
            string text = File.ReadAllText(manifest);
            var m = Regex.Match(text, @"\{[^{}]*""id""\s*:\s*""FSO""[^{}]*\}");
            if (!m.Success) return null;
            var v = Regex.Match(m.Value, @"""version""\s*:\s*""(?<v>[0-9.]+)""");
            return v.Success ? v.Groups["v"].Value : null;
        } catch { return null; }
    }

    // Rank an executable by the CPU features its build needs; -1 when this CPU cannot run it.
    static int Rank(string exe) {
        string name = Path.GetFileName(exe).ToUpperInvariant();
        if (name.Contains("AVX2")) return Has(PF_AVX2) ? 3 : -1;
        if (name.Contains("AVX")) return Has(PF_AVX) ? 2 : -1;
        return 1;
    }

    static EngineInfo FromFolder(string folder, string title) {
        if (!Directory.Exists(folder)) return null;
        string exe = Directory.GetFiles(folder, "fs2_open_*.exe", SearchOption.AllDirectories)
            .Where(f => Path.GetFileName(f).IndexOf("FASTDBG", StringComparison.OrdinalIgnoreCase) < 0)
            .Where(f => Rank(f) >= 0 && (File.Exists(Path.Combine(Path.GetDirectoryName(f), "SDL3.dll")) || File.Exists(Path.Combine(Path.GetDirectoryName(f), "SDL2.dll"))))
            .OrderByDescending(Rank).ThenBy(f => f.Length).FirstOrDefault();
        if (exe == null) return null;
        bool sdl3 = File.Exists(Path.Combine(Path.GetDirectoryName(exe), "SDL3.dll"));
        string name = Path.GetFileNameWithoutExtension(exe).ToUpperInvariant();
        string cpu = name.Contains("AVX2") ? "AVX2" : name.Contains("AVX") ? "AVX" : "SSE2";
        return new EngineInfo { Folder = folder, Exe = exe, Sdl3 = sdl3, Label = title + " (" + (sdl3 ? "SDL3" : "SDL2") + ", " + cpu + ")" };
    }

    // The SDL3 engine package a Fate of the Galaxy 2 release depends on: the version in its own manifest, or the one every 2.x
    // release so far has used when the manifest does not say.
    internal const string Fotg2EngineId = "FSO_2601SDL3", Fotg2DefaultEngine = "26.0.1-1";
    internal static string Fotg2EngineVersion(string manifest) {
        try {
            var m = Regex.Match(File.ReadAllText(manifest), @"\{[^{}]*""id""\s*:\s*""" + Fotg2EngineId + @"""[^{}]*\}");
            var v = m.Success ? Regex.Match(m.Value, @"""version""\s*:\s*""(?<v>[^""]+)""") : null;
            return v != null && v.Success ? v.Groups["v"].Value.Trim() : null;
        } catch { return null; }
    }
    static int[] Parts(string version) {
        var numbers = new List<int>();
        foreach (string piece in Regex.Split(version, @"[.\-]")) { int n; if (Int32.TryParse(piece, out n)) numbers.Add(n); }
        return numbers.ToArray();
    }
    static int Compare(int[] a, int[] b) {
        for (int i = 0; i < Math.Max(a.Length, b.Length); i++) {
            int p = i < a.Length ? a[i] : 0, q = i < b.Length ? b[i] : 0;
            if (p != q) return p < q ? -1 : 1;
        }
        return 0;
    }
    // Why an engine package folder is unusable, in the words a player can act on; null when it is fine.
    static string WhyUnusable(string folder, string what) {
        if (!Directory.Exists(folder)) return what + " is not installed (the folder " + folder + " does not exist).";
        var exes = Directory.GetFiles(folder, "fs2_open_*.exe", SearchOption.AllDirectories).Where(f => Path.GetFileName(f).IndexOf("FASTDBG", StringComparison.OrdinalIgnoreCase) < 0).ToArray();
        if (exes.Length == 0) return what + " is installed but holds no fs2_open executable (" + folder + ").";
        if (!exes.Any(f => Rank(f) >= 0)) return what + " has no build this CPU can run (" + folder + ").";
        if (!exes.Any(f => Rank(f) >= 0 && File.Exists(Path.Combine(Path.GetDirectoryName(f), "SDL3.dll")))) return what + " is missing SDL3.dll beside its executable (" + folder + ").";
        return null;
    }

    // The engine a Fate of the Galaxy 2 release runs on: the SDL3 package its own manifest names (never a different FSO build),
    // looked up in the library's bin folder. It does not depend on MyMod existing, so Setup can check a clean library before
    // installing. On failure, problem says which release was looked at, where, and what is missing.
    public static EngineInfo FindFotG2Engine(string root, string release, out string problem) {
        problem = null;
        if (release == null) release = FotG2.SupportedInstalled(root) ?? FotG2.Newest(root);
        if (release == null) { problem = "No Fate of the Galaxy 2 release is installed in " + GameLayout.Library(root) + "."; return null; }
        string manifest = FotG2.Manifest(root, release);
        if (!File.Exists(manifest)) { problem = "The manifest of Fate of the Galaxy " + release + " is missing (" + manifest + "). Repair the game in Knossos."; return null; }
        string wanted = Fotg2EngineVersion(manifest) ?? Fotg2DefaultEngine;
        string folder;
        string min = wanted.StartsWith(">=") ? wanted.Substring(2).Trim() : null;
        string label = "FSO " + (min ?? wanted);
        if (min == null) folder = Path.Combine(Bin(root), Fotg2EngineId + "-" + wanted);
        else {
            // A range: the newest installed package that satisfies it.
            string prefix = Fotg2EngineId + "-";
            folder = Directory.Exists(Bin(root)) ? Directory.GetDirectories(Bin(root), prefix + "*")
                .Where(d => Compare(Parts(Path.GetFileName(d).Substring(prefix.Length)), Parts(min)) >= 0)
                .OrderByDescending(d => Parts(Path.GetFileName(d).Substring(prefix.Length)), Comparer<int[]>.Create(Compare)).FirstOrDefault() : null;
            if (folder == null) folder = Path.Combine(Bin(root), prefix + min);
            else label = "FSO " + Path.GetFileName(folder).Substring(prefix.Length);
        }
        var engine = FromFolder(folder, label);
        if (engine != null && !engine.Sdl3) engine = null;
        if (engine == null)
            problem = "Fate of the Galaxy " + release + " runs on the engine package " + Fotg2EngineId + " " + wanted + ", but "
                + (WhyUnusable(folder, Fotg2EngineId + " " + wanted) ?? "it could not be used (" + folder + ")") + " Repair or verify the game in Knossos so it installs its engine, then try again.";
        return engine;
    }
    // The engine to launch for this game folder and FotG release, or null.
    public static EngineInfo FindEngine(string root, string gameVersion) { string problem; return FindEngine(root, gameVersion, out problem); }
    public static EngineInfo FindEngine(string root, string gameVersion, out string problem) {
        problem = null;
        try {
            if (FotG2.IsFotG2(gameVersion) || (gameVersion == null && HasMyMod(root)))
                return FindFotG2Engine(root, gameVersion, out problem);
            var sdl3 = FromFolder(Path.Combine(Bin(root), Sdl3Package), "FSO 26.0.1-SDL3");
            if (sdl3 != null) return sdl3;
            string manifest = Path.Combine(GameLayout.Library(root), "FotG_R", "FotG_R-" + gameVersion, "mod.json");
            string wanted = gameVersion != null ? DependencyVersion(manifest) : null;
            if (wanted != null) {
                var dep = FromFolder(Path.Combine(Bin(root), "FSO-" + wanted), "FSO " + wanted);
                if (dep != null) return dep;
            }
            if (!Directory.Exists(Bin(root))) return null;
            foreach (string folder in Directory.GetDirectories(Bin(root), "FSO-*").OrderByDescending(d => VersionOf(d))) {
                var found = FromFolder(folder, "FSO " + Path.GetFileName(folder).Substring(4));
                if (found != null) return found;
            }
        } catch (IOException) { } catch (UnauthorizedAccessException) { }
        string wantedFso = gameVersion != null ? DependencyVersion(Path.Combine(GameLayout.Library(root), "FotG_R", "FotG_R-" + gameVersion, "mod.json")) : null;
        problem = "Fate of the Galaxy " + (gameVersion ?? "(unknown version)") + " needs FSO " + (wantedFso ?? "26.0.1") + ", but no usable engine was found in " + Bin(root) + ".";
        return null;
    }
    static Version VersionOf(string folder) { Version v; return Version.TryParse(Path.GetFileName(folder).Substring(4), out v) ? v : new Version(0, 0); }

    public static bool SelfTest() {
        string temp = Path.Combine(Path.GetTempPath(), "FotGEngineSelfTest-" + Guid.NewGuid().ToString("N"));
        try {
            string bin = Path.Combine(temp, "kn_portable", "Library", "bin");
            string fotg = Path.Combine(temp, "kn_portable", "Library", "FotG_R", "FotG_R-1.1.2");
            Directory.CreateDirectory(fotg);
            File.WriteAllText(Path.Combine(fotg, "mod.json"), "{\"packages\":[{\"name\":\"FG_Core\",\"dependencies\":[{\"id\":\"FSO\",\"version\":\"26.0.1\",\"packages\":[]}]}]}");
            if (FindEngine(temp, "1.1.2") != null) return false;
            // A clean Knossos install: FSO 26.0.1 with one SDL2 build.
            string sse2 = Path.Combine(bin, "FSO-26.0.1", "windows", "x64");
            Directory.CreateDirectory(sse2);
            File.WriteAllText(Path.Combine(sse2, "fs2_open_26_0_1_x64_SSE2.exe"), "");
            File.WriteAllText(Path.Combine(sse2, "fs2_open_26_0_1_x64_SSE2-FASTDBG.exe"), "");
            File.WriteAllText(Path.Combine(sse2, "SDL2.dll"), "");
            var e = FindEngine(temp, "1.1.2");
            if (e == null || e.Sdl3 || !e.Exe.EndsWith("fs2_open_26_0_1_x64_SSE2.exe") || e.Label != "FSO 26.0.1 (SDL2, SSE2)") return false;
            // An older install that still has the SDL3 package uses it.
            string s3 = Path.Combine(bin, Sdl3Package, "windows-x64");
            Directory.CreateDirectory(s3);
            File.WriteAllText(Path.Combine(s3, "fs2_open_26_0_1_sdl3_x64_SSE2.exe"), "");
            File.WriteAllText(Path.Combine(s3, "SDL3.dll"), "");
            e = FindEngine(temp, "1.1.2");
            if (!(e != null && e.Sdl3 && e.Exe.EndsWith("fs2_open_26_0_1_sdl3_x64_SSE2.exe"))) return false;
            return Fotg2SelfTest();
        } catch { return false; }
        finally { try { Directory.Delete(temp, true); } catch { } }
    }

    static void MakeFotg2(string root, string release, string engineVersion) {
        string folder = FotG2.Folder(root, release);
        Directory.CreateDirectory(folder);
        File.WriteAllText(Path.Combine(folder, "mod.json"), "{\"id\":\"FotG_2\",\"version\":\"" + release + "\",\"packages\":[{\"name\":\"FG_Core\",\"dependencies\":[{\"id\":\"" + Fotg2EngineId + "\",\"version\":\"" + engineVersion + "\",\"packages\":[]}]}]}");
    }
    static void MakeEngine(string root, string version, bool sdl3Dll) {
        string folder = Path.Combine(Bin(root), Fotg2EngineId + "-" + version, "windows-x64");
        Directory.CreateDirectory(folder);
        File.WriteAllText(Path.Combine(folder, "fs2_open_26_0_1_sdl3_x64_SSE2.exe"), "");
        if (sdl3Dll) File.WriteAllText(Path.Combine(folder, "SDL3.dll"), "");
    }

    // Fate of the Galaxy 2 engine lookup and release choice: clean library with no MyMod, a missing or broken engine,
    // side-by-side releases, a game update newer than this build, and the engine named by the manifest and no other.
    static bool Fotg2SelfTest() {
        string temp = Path.Combine(Path.GetTempPath(), "FotGFotg2SelfTest-" + Guid.NewGuid().ToString("N"));
        try {
            string problem;
            // 1. Clean 2.0.5-only library, no MyMod, with an SDL2 FSO build and a newer SDL3 build that must not be picked.
            string a = Path.Combine(temp, "a");
            MakeFotg2(a, "2.0.5", "26.0.1-1");
            MakeEngine(a, "26.0.1-1", true);
            MakeEngine(a, "26.0.9-1", true);
            Directory.CreateDirectory(Path.Combine(Bin(a), "FSO-26.0.1", "windows", "x64"));
            File.WriteAllText(Path.Combine(Bin(a), "FSO-26.0.1", "windows", "x64", "fs2_open_26_0_1_x64_SSE2.exe"), "");
            File.WriteAllText(Path.Combine(Bin(a), "FSO-26.0.1", "windows", "x64", "SDL2.dll"), "");
            if (HasMyMod(a)) return false;
            var e = FindEngine(a, "2.0.5", out problem);
            if (e == null || !e.Sdl3 || e.Folder.IndexOf("FSO_2601SDL3-26.0.1-1", StringComparison.Ordinal) < 0 || problem != null) return false;
            // 2. Looking for the engine is read-only: no MyMod was created.
            if (HasMyMod(a) || Directory.GetDirectories(Path.Combine(GameLayout.Library(a), "FotG_2")).Length != 1) return false;
            // 3. The engine the manifest names is missing: say which release, the path and what is missing.
            string b = Path.Combine(temp, "b");
            MakeFotg2(b, "2.0.5", "26.0.1-1");
            MakeEngine(b, "26.0.9-1", true);
            e = FindEngine(b, "2.0.5", out problem);
            if (e != null || problem == null || !problem.Contains("2.0.5") || !problem.Contains("FSO_2601SDL3-26.0.1-1") || !problem.Contains("not installed")) return false;
            // 4. Engine present without SDL3.dll.
            string c = Path.Combine(temp, "c");
            MakeFotg2(c, "2.0.5", "26.0.1-1");
            MakeEngine(c, "26.0.1-1", false);
            e = FindEngine(c, "2.0.5", out problem);
            if (e != null || problem == null || !problem.Contains("SDL3.dll")) return false;
            // 5. 2.0.4 and 2.0.5 side by side: the newest validated release is the one started.
            string d = Path.Combine(temp, "d");
            MakeFotg2(d, "2.0.4", "26.0.1-1"); MakeFotg2(d, "2.0.5", "26.0.1-1"); MakeEngine(d, "26.0.1-1", true);
            string newer;
            if (FotG2.Launchable(d, out newer) != "2.0.5" || newer != null) return false;
            // 6. A game update newer than this build is reported, not started; Setup's record (the override) makes it startable.
            MakeFotg2(d, "2.9.9", "26.0.1-1");
            if (FotG2.Launchable(d, out newer) != "2.0.5" || newer != "2.9.9") return false;
            Directory.CreateDirectory(Path.Combine(d, "Flight Control Console"));
            File.WriteAllText(FotG2.RecordPath(d), "2.9.9");
            if (FotG2.Launchable(d, out newer) != "2.9.9" || newer != null) return false;
            // 7. Only an unvalidated release is installed: nothing validated, and it is offered to the player instead.
            string f = Path.Combine(temp, "f");
            MakeFotg2(f, "2.9.9", "26.0.1-1");
            if (FotG2.Launchable(f, out newer) != null || newer != "2.9.9") return false;
            // 7b. The same release with the engine and default controls of the tested ones is accepted without asking.
            Directory.CreateDirectory(Path.Combine(FotG2.Folder(f, "2.9.9"), "data", "tables"));
            File.WriteAllText(Path.Combine(FotG2.Folder(f, "2.9.9"), "data", "tables", "Controlconfigdefaults.tbl"), "stock");
            string stockHash = BitConverter.ToString(System.Security.Cryptography.SHA256.Create().ComputeHash(System.Text.Encoding.ASCII.GetBytes("stock"))).Replace("-", "").ToLowerInvariant();
            if (FotG2.Launchable(f, out newer, new[] { stockHash }) != "2.9.9" || newer != null) return false;
            if (FotG2.Launchable(f, out newer, new[] { "00" }) != null) return false;
            // 8. The engine package is the one the manifest names, even when a different one is newer.
            string g = Path.Combine(temp, "g");
            MakeFotg2(g, "2.0.5", "26.0.2-1"); MakeEngine(g, "26.0.1-1", true); MakeEngine(g, "26.0.2-1", true);
            e = FindEngine(g, "2.0.5", out problem);
            return e != null && e.Folder.EndsWith("FSO_2601SDL3-26.0.2-1");
        } catch { return false; }
        finally { try { Directory.Delete(temp, true); } catch { } }
    }
}
