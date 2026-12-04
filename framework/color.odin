package framework

import "core:math"

// 8-bit per channel RGBA color ({r, g, b, a}, each in 0..255).
Color :: [4]u8

// Construct an opaque Color from 8-bit red, green, and blue channels (alpha = 255).
color_rgb :: #force_inline proc "contextless" (r, g, b: u8) -> Color {
	return {r, g, b, 255}
}

// Construct a Color from 8-bit red, green, blue, and alpha channels.
color_rgba :: #force_inline proc "contextless" (r, g, b, a: u8) -> Color {
	return {r, g, b, a}
}

// Construct a Color from a packed 24-bit 0xRRGGBB integer plus optional alpha (defaults to 255).
color_hex :: #force_inline proc "contextless" (rgb: u32, alpha: u8 = 255) -> Color {
	return {
		u8((rgb >> 16) & 0xFF),
		u8((rgb >> 8) & 0xFF),
		u8(rgb & 0xFF),
		alpha,
	}
}

// Construct a Color from a packed 32-bit 0xRRGGBBAA integer.
color_hex_rgba :: #force_inline proc "contextless" (rgba: u32) -> Color {
	return {
		u8((rgba >> 24) & 0xFF),
		u8((rgba >> 16) & 0xFF),
		u8((rgba >> 8) & 0xFF),
		u8(rgba & 0xFF),
	}
}

// Construct a Color from normalized floating-point channels in [0..1] (clamped).
color_from_f32 :: #force_inline proc "contextless" (r, g, b: f32, a: f32 = 1.0) -> Color {
	return {
		u8(clamp(math.round(r * 255.0), f32(0), f32(255))),
		u8(clamp(math.round(g * 255.0), f32(0), f32(255))),
		u8(clamp(math.round(b * 255.0), f32(0), f32(255))),
		u8(clamp(math.round(a * 255.0), f32(0), f32(255))),
	}
}

// Convert an 8-bit RGBA Color to normalized [0..1] floats (useful for HLSL shader uniforms).
color_to_f32 :: #force_inline proc "contextless" (c: Color) -> [4]f32 {
	INV :: f32(1.0 / 255.0)
	return {f32(c[0]) * INV, f32(c[1]) * INV, f32(c[2]) * INV, f32(c[3]) * INV}
}

// Lighten c toward WHITE by amount in [0..1] while preserving its alpha channel.
color_lighten :: #force_inline proc "contextless" (c: Color, amount: f32) -> Color {
	out := color_lerp(c, WHITE, amount)
	out[3] = c[3]
	return out
}

// Darken c toward BLACK by amount in [0..1] while preserving its alpha channel.
color_darken :: #force_inline proc "contextless" (c: Color, amount: f32) -> Color {
	out := color_lerp(c, BLACK, amount)
	out[3] = c[3]
	return out
}

// -----------------------------------------------------------------------------
// Standard Named Colors (Full XNA/MonoGame & CSS3/X11 Palette + Game-Dev Staples)
// -----------------------------------------------------------------------------

TRANSPARENT :: Color{0, 0, 0, 0}
BLACK       :: Color{0, 0, 0, 255}
WHITE       :: Color{255, 255, 255, 255}

// Standard XNA / MonoGame / CSS3 / X11 named colors (alphabetical).
ALICE_BLUE              :: Color{240, 248, 255, 255}
ANTIQUE_WHITE           :: Color{250, 235, 215, 255}
AQUA                    :: Color{0, 255, 255, 255}
AQUAMARINE              :: Color{127, 255, 212, 255}
AZURE                   :: Color{240, 255, 255, 255}
BEIGE                   :: Color{245, 245, 220, 255}
BISQUE                  :: Color{255, 228, 196, 255}
BLANCHED_ALMOND         :: Color{255, 235, 205, 255}
BLUE                    :: Color{0, 0, 255, 255}
BLUE_VIOLET             :: Color{138, 43, 226, 255}
BROWN                   :: Color{165, 42, 42, 255}
BURLY_WOOD              :: Color{222, 184, 135, 255}
CADET_BLUE              :: Color{95, 158, 160, 255}
CHARTREUSE              :: Color{127, 255, 0, 255}
CHOCOLATE               :: Color{210, 105, 30, 255}
CORAL                   :: Color{255, 127, 80, 255}
CORNFLOWER_BLUE         :: Color{100, 149, 237, 255}
CORNSILK                :: Color{255, 248, 220, 255}
CRIMSON                 :: Color{220, 20, 60, 255}
CYAN                    :: Color{0, 255, 255, 255}
DARK_BLUE               :: Color{0, 0, 139, 255}
DARK_CYAN               :: Color{0, 139, 139, 255}
DARK_GOLDENROD          :: Color{184, 134, 11, 255}
DARK_GRAY               :: Color{169, 169, 169, 255}
DARK_GREY               :: DARK_GRAY
DARK_GREEN              :: Color{0, 100, 0, 255}
DARK_KHAKI              :: Color{189, 183, 107, 255}
DARK_MAGENTA            :: Color{139, 0, 139, 255}
DARK_OLIVE_GREEN        :: Color{85, 107, 47, 255}
DARK_ORANGE             :: Color{255, 140, 0, 255}
DARK_ORCHID             :: Color{153, 50, 204, 255}
DARK_RED                :: Color{139, 0, 0, 255}
DARK_SALMON             :: Color{233, 150, 122, 255}
DARK_SEA_GREEN          :: Color{143, 188, 143, 255}
DARK_SLATE_BLUE         :: Color{72, 61, 139, 255}
DARK_SLATE_GRAY         :: Color{47, 79, 79, 255}
DARK_SLATE_GREY         :: DARK_SLATE_GRAY
DARK_TURQUOISE          :: Color{0, 206, 209, 255}
DARK_VIOLET             :: Color{148, 0, 211, 255}
DEEP_PINK               :: Color{255, 20, 147, 255}
DEEP_SKY_BLUE           :: Color{0, 191, 255, 255}
DIM_GRAY                :: Color{105, 105, 105, 255}
DIM_GREY                :: DIM_GRAY
DODGER_BLUE             :: Color{30, 144, 255, 255}
FIREBRICK               :: Color{178, 34, 34, 255}
FLORAL_WHITE            :: Color{255, 250, 240, 255}
FOREST_GREEN            :: Color{34, 139, 34, 255}
FUCHSIA                 :: Color{255, 0, 255, 255}
GAINSBORO               :: Color{220, 220, 220, 255}
GHOST_WHITE             :: Color{248, 248, 255, 255}
GOLD                    :: Color{255, 215, 0, 255}
GOLDENROD               :: Color{218, 165, 32, 255}
GRAY                    :: Color{128, 128, 128, 255}
GREY                    :: GRAY
GREEN                   :: Color{0, 128, 0, 255}
GREEN_YELLOW            :: Color{173, 255, 47, 255}
HONEYDEW                :: Color{240, 255, 240, 255}
HOT_PINK                :: Color{255, 105, 180, 255}
INDIAN_RED              :: Color{205, 92, 92, 255}
INDIGO                  :: Color{75, 0, 130, 255}
IVORY                   :: Color{255, 255, 240, 255}
KHAKI                   :: Color{240, 230, 140, 255}
LAVENDER                :: Color{230, 230, 250, 255}
LAVENDER_BLUSH          :: Color{255, 240, 245, 255}
LAWN_GREEN              :: Color{124, 252, 0, 255}
LEMON_CHIFFON           :: Color{255, 250, 205, 255}
LIGHT_BLUE              :: Color{173, 216, 230, 255}
LIGHT_CORAL             :: Color{240, 128, 128, 255}
LIGHT_CYAN              :: Color{224, 255, 255, 255}
LIGHT_GOLDENROD_YELLOW  :: Color{250, 250, 210, 255}
LIGHT_GRAY              :: Color{211, 211, 211, 255}
LIGHT_GREY              :: LIGHT_GRAY
LIGHT_GREEN             :: Color{144, 238, 144, 255}
LIGHT_PINK              :: Color{255, 182, 193, 255}
LIGHT_SALMON            :: Color{255, 160, 122, 255}
LIGHT_SEA_GREEN         :: Color{32, 178, 170, 255}
LIGHT_SKY_BLUE          :: Color{135, 206, 250, 255}
LIGHT_SLATE_GRAY        :: Color{119, 136, 153, 255}
LIGHT_SLATE_GREY        :: LIGHT_SLATE_GRAY
LIGHT_STEEL_BLUE        :: Color{176, 196, 222, 255}
LIGHT_YELLOW            :: Color{255, 255, 224, 255}
LIME                    :: Color{0, 255, 0, 255}
LIME_GREEN              :: Color{50, 205, 50, 255}
LINEN                   :: Color{250, 240, 230, 255}
MAGENTA                 :: Color{255, 0, 255, 255}
MAROON                  :: Color{128, 0, 0, 255}
MEDIUM_AQUAMARINE       :: Color{102, 205, 170, 255}
MEDIUM_BLUE             :: Color{0, 0, 205, 255}
MEDIUM_ORCHID           :: Color{186, 85, 211, 255}
MEDIUM_PURPLE           :: Color{147, 112, 219, 255}
MEDIUM_SEA_GREEN        :: Color{60, 179, 113, 255}
MEDIUM_SLATE_BLUE       :: Color{123, 104, 238, 255}
MEDIUM_SPRING_GREEN     :: Color{0, 250, 154, 255}
MEDIUM_TURQUOISE        :: Color{72, 209, 204, 255}
MEDIUM_VIOLET_RED       :: Color{199, 21, 133, 255}
MIDNIGHT_BLUE           :: Color{25, 25, 112, 255}
MINT_CREAM              :: Color{245, 255, 250, 255}
MISTY_ROSE              :: Color{255, 228, 225, 255}
MOCCASIN                :: Color{255, 228, 181, 255}
NAVAJO_WHITE            :: Color{255, 222, 173, 255}
NAVY                    :: Color{0, 0, 128, 255}
OLD_LACE                :: Color{253, 245, 230, 255}
OLIVE                   :: Color{128, 128, 0, 255}
OLIVE_DRAB              :: Color{107, 142, 35, 255}
ORANGE                  :: Color{255, 165, 0, 255}
ORANGE_RED              :: Color{255, 69, 0, 255}
ORCHID                  :: Color{218, 112, 214, 255}
PALE_GOLDENROD          :: Color{238, 232, 170, 255}
PALE_GREEN              :: Color{152, 251, 152, 255}
PALE_TURQUOISE          :: Color{175, 238, 238, 255}
PALE_VIOLET_RED         :: Color{219, 112, 147, 255}
PAPAYA_WHIP             :: Color{255, 239, 213, 255}
PEACH_PUFF              :: Color{255, 218, 185, 255}
PERU                    :: Color{205, 133, 63, 255}
PINK                    :: Color{255, 192, 203, 255}
PLUM                    :: Color{221, 160, 221, 255}
POWDER_BLUE             :: Color{176, 224, 230, 255}
PURPLE                  :: Color{128, 0, 128, 255}
REBECCA_PURPLE          :: Color{102, 51, 153, 255}
RED                     :: Color{255, 0, 0, 255}
ROSY_BROWN              :: Color{188, 143, 143, 255}
ROYAL_BLUE              :: Color{65, 105, 225, 255}
SADDLE_BROWN            :: Color{139, 69, 19, 255}
SALMON                  :: Color{250, 128, 114, 255}
SANDY_BROWN             :: Color{244, 164, 96, 255}
SEA_GREEN               :: Color{46, 139, 87, 255}
SEA_SHELL               :: Color{255, 245, 238, 255}
SIENNA                  :: Color{160, 82, 45, 255}
SILVER                  :: Color{192, 192, 192, 255}
SKY_BLUE                :: Color{135, 206, 235, 255}
SLATE_BLUE              :: Color{106, 90, 205, 255}
SLATE_GRAY              :: Color{112, 128, 144, 255}
SLATE_GREY              :: SLATE_GRAY
SNOW                    :: Color{255, 250, 250, 255}
SPRING_GREEN            :: Color{0, 255, 127, 255}
STEEL_BLUE              :: Color{70, 130, 180, 255}
TAN                     :: Color{210, 180, 140, 255}
TEAL                    :: Color{0, 128, 128, 255}
THISTLE                 :: Color{216, 191, 216, 255}
TOMATO                  :: Color{255, 99, 71, 255}
TURQUOISE               :: Color{64, 224, 208, 255}
VIOLET                  :: Color{238, 130, 238, 255}
WHEAT                   :: Color{245, 222, 179, 255}
WHITE_SMOKE             :: Color{245, 245, 245, 255}
YELLOW                  :: Color{255, 255, 0, 255}
YELLOW_GREEN            :: Color{154, 205, 50, 255}

// Additional game-dev & modern UI palette favorites.
CHARCOAL                :: Color{36, 40, 50, 255}
OBSIDIAN                :: Color{18, 22, 32, 255}
SLATE_DARK              :: Color{30, 41, 59, 255}
AMBER                   :: Color{245, 158, 11, 255}
EMERALD                 :: Color{16, 185, 129, 255}
ROSE                    :: Color{244, 63, 94, 255}
COBALT                  :: Color{0, 71, 171, 255}
COPPER                  :: Color{184, 115, 51, 255}
BRONZE                  :: Color{205, 127, 50, 255}
CREAM                   :: Color{255, 253, 208, 255}
MINT                    :: Color{62, 180, 137, 255}
PEACH                   :: Color{255, 203, 164, 255}
LILAC                   :: Color{200, 162, 200, 255}
RUBY                    :: Color{224, 17, 95, 255}
SAPPHIRE                :: Color{15, 82, 186, 255}
JADE                    :: Color{0, 168, 107, 255}
OCHRE                   :: Color{204, 119, 34, 255}
SEPIA                   :: Color{112, 66, 20, 255}
BURGUNDY                :: Color{128, 0, 32, 255}
CERULEAN                :: Color{0, 123, 167, 255}
PERIWINKLE              :: Color{204, 204, 255, 255}
CHARTREUSE_BRIGHT       :: Color{223, 255, 0, 255}
ELECTRIC_BLUE           :: Color{125, 249, 255, 255}
NEON_GREEN              :: Color{57, 255, 20, 255}
NEON_PINK               :: Color{255, 16, 240, 255}
NEON_PURPLE             :: Color{176, 38, 255, 255}
SUNSET_ORANGE           :: Color{253, 94, 83, 255}
MONO_ORANGE             :: Color{231, 60, 0, 255}
