NEON DISTRICT  v1.0
===================

An isometric cyberpunk arcade shooter. One night, one market, one way out.

You are sent into Sector 7's night market to cut through Kessler's crew and
leave by the east service exit. Combat is fast and lethal: two or three hits
will kill you, and one good swing will kill them. Score comes from kills,
combos, multi-kills, speed, accuracy and staying untouched.


HOW TO START
------------
Double-click NEON_DISTRICT.exe.

Windows may show a SmartScreen warning because the executable is not code
signed. Choose "More info" -> "Run anyway", or build from source with Godot
4.7.2 using the included project.

To run from source instead of the executable, open the project folder in
Godot 4.7.2, or double-click PLAY.bat — it finds a Godot executable on PATH,
via winget, or as a local copy and launches the project for you.


CONTROLS
--------
  WASD / arrow keys   Move
  Mouse               Aim
  Left mouse          Attack (shoot, or swing a melee weapon)
  Right mouse         Throw the current weapon
  Space               Punch (works while holding a gun)
  R                   Reload
  G                   Drop the current weapon
  Q / mouse wheel     Holster or draw the weapon
  E                   Open a nearby door
  Esc                 Pause
  F5                  Restart the mission


SYSTEM REQUIREMENTS
-------------------
  OS        Windows 10 or 11, 64-bit
  CPU       Dual-core 2.0 GHz or better
  RAM       4 GB
  GPU       Any GPU with OpenGL 3.3 / Direct3D 11 support
  Storage   ~60 MB
  Display   1280x720 minimum; 1920x1080 recommended

Rendering uses Godot's Compatibility renderer (OpenGL), so it runs on integrated
graphics.


SAVES
-----
Settings and high scores are stored per user, outside the game folder:

  %APPDATA%\Godot\app_userdata\NEON DISTRICT\settings.cfg
  %APPDATA%\Godot\app_userdata\NEON DISTRICT\highscores.json

Deleting those files resets settings and the leaderboard. Nothing is written to
the installation directory.


KNOWN LIMITATIONS
-----------------
- One mission (NEON MARKET). No level select or mid-run save.
- All artwork and audio are procedurally generated placeholders, intended for a
  production art and sound pass.
- Enemies separate locally but do not path around each other as a group.
- The leaderboard is global, not per mission.
- No gamepad support yet; keyboard and mouse only.
- The build is not code signed.
