## One full-app palette (board + UI chrome). Each scheme is saved as a .tres
## under res://Asset/ColorSchemes/ and registered in
## [member GlobalState.color_schemes], so it can be edited with color pickers
## in the inspector.
class_name ColorScheme
extends Resource

## Highest possible mine count around a cell (a triangle cell has 12
## neighbors). Number styling is spread over 1 to this.
const MAX_COUNT: int = 12

## Reveal animation personality for safe cells.
enum RevealStyle { POP, SNAP, FLOAT, FADE, CALM }

## Human-readable name displayed in the theme picker.
@export var display_name: String = "Modern"

@export_group("Board")
## Screen clear color; also shows through the gaps between cells.
@export var background: Color = Color.WHITE
## Fill of cells not revealed yet, flagged ones included.
@export var unrevealed: Color = Color.GRAY
## Fill of revealed safe cells. Number colors must read well on it.
@export var revealed: Color = Color.WHITE
## Flag icon on flagged cells, drawn over [member unrevealed].
@export var flag: Color = Color.BLACK
## Exploded mine fill, and the flag color of wrongly placed flags at game
## over. Keep it distinct from [member flag]. The mine icon is drawn white
## on top of it.
@export var danger: Color = Color.RED
## Fill of the unrevealed neighbors of a held revealed cell.
@export var highlight: Color = Color.YELLOW
## Number color for a count of 1. Higher counts blend toward
## [member number_dark], reaching it at [constant MAX_COUNT]. Must stay
## readable on [member revealed].
@export var number_light: Color = Color.GRAY
## Number color for a count of [constant MAX_COUNT].
@export var number_dark: Color = Color.BLACK

@export_group("HUD")
## Segmented track fill, defuse button background, and neutral badge fill.
@export var accent: Color = Color.WHITE
## Primary action button fill (e.g. PLAY DAILY, Account, Settings, Back).
@export var primary: Color = Color.ORANGE
## Text and icon color drawn on top of [member primary].
@export var primary_text: Color = Color.BLACK
## Elevated card / modal background (e.g. settings, leaderboard, account).
@export var surface: Color = Color.WHITE
## Hero dark card background (e.g. Daily Challenge card, PLAY button, active segmented pill).
@export var card_dark: Color = Color(0.102, 0.133, 0.188, 1)
## Subtle border and divider color on [member surface].
@export var border: Color = Color(0.886, 0.91, 0.941, 1)
## Secondary / muted text color on [member surface].
@export var muted_text: Color = Color(0.42, 0.447, 0.502, 1)
## Text color for dark surfaces (e.g. labels on [member card_dark]).
@export var inverse_text: Color = Color.WHITE
## Primary text and icon color drawn on [member surface] and [member background].
@export var hud_text: Color = Color.BLACK

@export_group("Style & Feel")
## Procedural corner rounding (px) applied to cell polygons (0 = sharp).
@export_range(0.0, 12.0, 0.5) var corner_radius: float = 4.0
## Optional outline width (px) around each cell (0 = no outline).
@export_range(0.0, 4.0, 0.5) var cell_border_width: float = 0.0
## Outline color drawn when [member cell_border_width] > 0.
@export var cell_border_color: Color = Color(0, 0, 0, 0)
## Reveal animation curve for safe cells.
@export var reveal_style: RevealStyle = RevealStyle.POP
## Whether this theme spawns reveal/chord/explosion particles.
@export var particles_enabled: bool = true
## Peak camera shake amplitude (px) on mine explosion (0 = no shake).
@export_range(0.0, 20.0, 0.5) var shake_intensity: float = 8.0


## Color for a revealed cell showing [param count] nearby mines.
func get_number_color(count: int) -> Color:
	return number_light.lerp(number_dark, number_level(count))


## Where [param count] sits on the 1 → [constant MAX_COUNT] scale, from
## 0.0 to 1.0. Shared by the number color and the number size (see
## [method CellBase.number_font_size]) so both grow together.
static func number_level(count: int) -> float:
	return clampf(float(count - 1) / float(MAX_COUNT - 1), 0.0, 1.0)
