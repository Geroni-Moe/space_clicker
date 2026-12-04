//! The player's structure: the industry it runs, the fleet docking there
//! after every boss, taking the crew in when the flagship falls, and the dock
//! screen that shows it (damage and all) with its production lines.

use bevy::prelude::*;

use crate::art::{Art, STRUCTURE_FRAMES, structure_sheet};
use crate::audio::Sfx;
use crate::battle::{Battle, Enemy};
use crate::economy::{BLUEPRINTS, MAX_LINES, STRUCTURES, fmt};
use crate::fleet::FleetShip;
use crate::fx::burst;
use crate::survival::Death;
use crate::ui::{Action, BASE_TAB, CYAN, DIM, GOLD, GREEN, RED, UiState, WHITE, body, bold, button, label};
use crate::{AppState, Game, HUD_H, PANEL_W};

pub struct StructurePlugin;

impl Plugin for StructurePlugin {
    fn build(&self, app: &mut App) {
        app.init_resource::<Dock>()
            .add_message::<DockAt>()
            .add_message::<Undock>()
            .add_systems(OnEnter(AppState::Playing), (|mut dock: ResMut<Dock>| *dock = Dock::default(), spawn_dock))
            .add_systems(
                Update,
                (produce, dock_at, dock_clock, undock, show_dock, show_lines, hud_status_update, death_wreck_update, animate_structures)
                    .chain()
                    .run_if(in_state(AppState::Playing)),
            );
    }
}

/// Seconds the fleet stays docked with nothing touched before it heads out again.
pub const AUTO_UNDOCK: f32 = 20.0;
/// UI pixels per structure art pixel.
const ART_SCALE: f32 = 2.0;
/// Most damage points any tier has (the Starhold's).
const MAX_PIPS: u32 = 5;

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum DockReason {
    /// A boss fell: the fleet comes home between sectors.
    #[default]
    Sector,
    /// The flagship was destroyed and the structure took the crew in.
    Rescue,
}

/// Send the fleet home to its structure.
#[derive(Message)]
pub struct DockAt {
    pub reason: DockReason,
    /// A damage point was repaired on the way in.
    pub repaired: bool,
}

/// Leave the structure and resume the fight.
#[derive(Message)]
pub struct Undock;

#[derive(Resource, Default)]
pub struct Dock {
    /// The dock screen is up.
    pub open: bool,
    pub reason: DockReason,
    pub repaired: bool,
    /// Seconds until the dock screen opens (explosions play first).
    pending: Option<f32>,
    /// Seconds left before the fleet undocks on its own.
    auto: f32,
    /// Seconds of hit shake and red flash on the structure (it just took damage).
    hit: f32,
    /// Seconds of white flash on the structure (it was just upgraded).
    flash: f32,
    /// Tab the shop showed before docking, restored after.
    prev_tab: usize,
}

impl Dock {
    /// The player did something: hold the fleet in dock a while longer.
    pub fn touch(&mut self) {
        if self.open {
            self.auto = AUTO_UNDOCK;
        }
    }

    /// The structure was anchored or upgraded: flash it.
    pub fn upgraded(&mut self) {
        self.flash = 0.6;
    }
}

/// Industry pays out whenever the run is live (in battle or docked), but not
/// while a menu or dialog has the game paused.
fn produce(time: Res<Time>, mut game: ResMut<Game>) {
    if !game.state.race_chosen || game.warping || game.dead || game.paused {
        return;
    }
    let income = game.state.industry() * time.delta_secs_f64();
    if income > 0.0 {
        game.state.earn(income);
    }
}

fn dock_at(
    mut commands: Commands,
    art: Res<Art>,
    mut reader: MessageReader<DockAt>,
    mut dock: ResMut<Dock>,
    mut battle: ResMut<Battle>,
    ships: Query<(Entity, &FleetShip)>,
    enemies: Query<(Entity, &Transform), With<Enemy>>,
    mut sfx: MessageWriter<Sfx>,
) {
    let Some(at) = reader.read().last() else { return };
    dock.reason = at.reason;
    dock.repaired = at.repaired;
    dock.pending = Some(match at.reason {
        DockReason::Sector => 1.0,
        DockReason::Rescue => 1.8,
    });
    if at.reason == DockReason::Rescue {
        // the escorts jump out after their crew and the enemy breaks off
        for (e, ship) in &ships {
            if ship.class.is_some() {
                burst(&mut commands, &art, "warp_in", ship.pos, 12.0, 18.0);
                commands.entity(e).despawn();
            }
        }
        for (e, tf) in &enemies {
            burst(&mut commands, &art, "warp_in", tf.translation.truncate(), 7.0, 20.0);
            commands.entity(e).despawn();
        }
        *battle = Battle::default();
        sfx.write(Sfx("warp"));
    }
}

fn dock_clock(
    time: Res<Time>,
    keys: Res<ButtonInput<KeyCode>>,
    game: Res<Game>,
    mut dock: ResMut<Dock>,
    mut ui: ResMut<UiState>,
    mut ships: Query<&mut FleetShip>,
    mut undock: MessageWriter<Undock>,
    mut sfx: MessageWriter<Sfx>,
) {
    let dt = time.delta_secs();
    dock.hit = (dock.hit - dt).max(0.0);
    dock.flash = (dock.flash - dt).max(0.0);
    if !game.docked {
        // the run moved on without undocking (a Warp Jump): forget the dock
        if dock.open || dock.pending.is_some() {
            dock.open = false;
            dock.pending = None;
        }
        return;
    }
    if let Some(left) = dock.pending {
        let left = left - dt;
        if left > 0.0 {
            dock.pending = Some(left);
            return;
        }
        // in through the doors: crews repair everything that came home
        dock.pending = None;
        dock.open = true;
        dock.auto = AUTO_UNDOCK;
        dock.prev_tab = ui.tab;
        ui.tab = BASE_TAB;
        for mut ship in &mut ships {
            ship.hp = ship.max_hp;
        }
        if dock.reason == DockReason::Rescue {
            dock.hit = 1.2;
            sfx.write(Sfx("explode_big"));
        } else {
            sfx.write(Sfx("warp"));
        }
        return;
    }
    if !dock.open || ui.modal.is_some() {
        return;
    }
    dock.auto -= dt;
    if dock.auto <= 0.0 || keys.just_pressed(KeyCode::Space) {
        undock.write(Undock);
    }
}

fn undock(
    mut reader: MessageReader<Undock>,
    mut game: ResMut<Game>,
    mut dock: ResMut<Dock>,
    mut ui: ResMut<UiState>,
    mut battle: ResMut<Battle>,
    mut sfx: MessageWriter<Sfx>,
) {
    if reader.read().count() == 0 || !dock.open {
        return;
    }
    game.docked = false;
    dock.open = false;
    if ui.tab == BASE_TAB {
        ui.tab = dock.prev_tab;
    }
    battle.intermission = 1.2;
    sfx.write(Sfx("warp"));
}

// ---------------------------------------------------------------------------
// Dock screen
// ---------------------------------------------------------------------------

#[derive(Component)]
struct DockRoot;
#[derive(Component)]
struct DockTitle;
#[derive(Component)]
struct DockSub;
#[derive(Component)]
struct DockName;
#[derive(Component)]
struct DockStatus;
#[derive(Component)]
struct DockIndustry;
#[derive(Component)]
struct DockHint;
#[derive(Component)]
struct UndockLabel;
/// The big picture of the structure on the dock screen.
#[derive(Component)]
struct DockArt;
/// One damage point on the dock screen's integrity bar.
#[derive(Component)]
struct Segment(u32);
#[derive(Component)]
struct LineProduct(usize);
#[derive(Component)]
struct LineOutput(usize);

/// An animated structure image; `sheet` is set by whoever owns it.
#[derive(Component, Default)]
struct StructureArt {
    sheet: Option<String>,
    shown: Option<String>,
}

fn spawn_dock(mut commands: Commands, art: Res<Art>) {
    commands
        .spawn((
            DespawnOnExit(AppState::Playing),
            DockRoot,
            Node {
                position_type: PositionType::Absolute,
                left: px(0),
                right: px(PANEL_W),
                top: px(HUD_H),
                bottom: px(0),
                flex_direction: FlexDirection::Column,
                align_items: AlignItems::Center,
                justify_content: JustifyContent::Center,
                row_gap: px(8),
                padding: UiRect::all(px(16)),
                display: Display::None,
                ..default()
            },
            BackgroundColor(Color::srgba(0.015, 0.02, 0.05, 0.88)),
            GlobalZIndex(10),
        ))
        .with_children(|p| {
            p.spawn((bold(&art, "", 24.0, CYAN), TextShadow::default(), DockTitle));
            p.spawn((body(&art, "", 16.0, WHITE), TextLayout::justify(Justify::Center), Node { max_width: px(620), ..default() }, DockSub));
            p.spawn(Node {
                width: percent(100),
                justify_content: JustifyContent::Center,
                align_items: AlignItems::Center,
                margin: UiRect::vertical(px(8)),
                flex_shrink: 0.0,
                ..default()
            })
            .with_children(|p| {
                p.spawn((art.ui_image(&structure_sheet(1, 0)), Node::default(), StructureArt::default(), DockArt));
            });
            p.spawn((bold(&art, "", 16.0, WHITE), DockName));
            p.spawn(Node { align_items: AlignItems::Center, column_gap: px(6), ..default() }).with_children(|p| {
                p.spawn((label(&art, "INTEGRITY", 16.0, DIM), Node { margin: UiRect::right(px(6)), ..default() }));
                for i in 0..MAX_PIPS {
                    p.spawn((Node { width: px(32), height: px(12), ..default() }, BackgroundColor(GREEN), Segment(i)));
                }
            });
            p.spawn((body(&art, "", 14.0, GOLD), DockStatus));
            p.spawn((bold(&art, "", 16.0, GOLD), DockIndustry));
            p.spawn(Node { column_gap: px(10), margin: UiRect::top(px(4)), ..default() }).with_children(|p| {
                for i in 0..MAX_LINES {
                    p.spawn(button(
                        &art,
                        Action::Line(i),
                        Node {
                            width: px(176),
                            height: px(58),
                            flex_direction: FlexDirection::Column,
                            justify_content: JustifyContent::Center,
                            padding: UiRect::axes(px(12), px(6)),
                            row_gap: px(4),
                            ..default()
                        },
                    ))
                    .with_children(|p| {
                        p.spawn((label(&art, "", 16.0, WHITE), LineProduct(i)));
                        p.spawn((body(&art, "", 14.0, GOLD), LineOutput(i)));
                    });
                }
            });
            p.spawn(body(&art, "Click a line to change what it builds. Buy and research blueprints in the Base tab.", 14.0, DIM));
            p.spawn((body(&art, "", 14.0, GOLD), DockHint));
            p.spawn(button(
                &art,
                Action::Undock,
                Node {
                    width: px(260),
                    height: px(48),
                    margin: UiRect::top(px(4)),
                    justify_content: JustifyContent::Center,
                    align_items: AlignItems::Center,
                    column_gap: px(10),
                    ..default()
                },
            ))
            .with_children(|p| {
                p.spawn((label(&art, "", 16.0, WHITE), UndockLabel));
                p.spawn(body(&art, "Space", 14.0, DIM));
            });
        });
}

fn set_text(text: &mut Text, s: String) {
    if text.0 != s {
        text.0 = s;
    }
}

#[allow(clippy::type_complexity)]
fn show_dock(
    time: Res<Time>,
    game: Res<Game>,
    dock: Res<Dock>,
    mut root: Single<&mut Node, With<DockRoot>>,
    mut texts: Query<
        (
            &mut Text,
            &mut TextColor,
            Has<DockTitle>,
            Has<DockSub>,
            Has<DockName>,
            Has<DockStatus>,
            Has<DockIndustry>,
            Has<DockHint>,
            Has<UndockLabel>,
        ),
        Or<(With<DockTitle>, With<DockSub>, With<DockName>, With<DockStatus>, With<DockIndustry>, With<DockHint>, With<UndockLabel>)>,
    >,
    mut picture: Single<(&mut StructureArt, &mut ImageNode, &mut Node), (With<DockArt>, Without<DockRoot>, Without<Segment>)>,
    mut segments: Query<(&Segment, &mut Node, &mut BackgroundColor), (Without<DockRoot>, Without<DockArt>)>,
) {
    let display = if dock.open { Display::Flex } else { Display::None };
    if root.display != display {
        root.display = display;
    }
    if !dock.open {
        return;
    }
    let s = &game.state;
    let Some(def) = s.structure_def() else { return };
    let t = time.elapsed_secs();
    let rescue = dock.reason == DockReason::Rescue;
    let critical = s.structure_damage + 1 >= def.max_damage;

    for (mut text, mut color, title, sub, name, status, industry, hint, undock) in &mut texts {
        if title {
            let (s, c) =
                if rescue { ("FLAGSHIP LOST".to_string(), RED) } else { (format!("DOCKED AT THE {}", def.name.to_uppercase()), CYAN) };
            set_text(&mut text, s);
            color.0 = c;
        } else if sub {
            let line = if rescue {
                format!(
                    "Your crew escaped to the {}, which took a hit covering them. A new flagship is fitted and the fight restarts at wave 1.",
                    def.name
                )
            } else {
                format!("Sector {} cleared. The fleet is home: every hull is repaired and resupplied.", s.sector.saturating_sub(1))
            };
            set_text(&mut text, line);
        } else if name {
            set_text(&mut text, format!("{}  -  {} STRUCTURE", def.name.to_uppercase(), def.size.to_uppercase()));
        } else if status {
            let (line, c) = match s.sectors_to_repair() {
                None if dock.repaired => ("Repair crews restored the last damage point. Fully intact".to_string(), GREEN),
                None => ("Fully intact".to_string(), GREEN),
                Some(_) if critical => ("Critical: one more flagship loss destroys it and ends the run".to_string(), RED),
                Some(n) => {
                    let fixed = if dock.repaired { "1 point repaired. " } else { "" };
                    let sectors = if n == 1 { "sector".to_string() } else { format!("{n} sectors") };
                    (format!("{fixed}Output -{:.0}%. Repairs 1 point in {sectors}", (1.0 - s.structure_condition()) * 100.0), GOLD)
                }
            };
            set_text(&mut text, line);
            color.0 = c;
        } else if industry {
            set_text(&mut text, format!("Industry +{} credits/s", fmt(s.industry())));
        } else if hint {
            let line = match s.structure_quote() {
                None => String::new(),
                Some((tier, req, _)) if s.max_sector < req => {
                    let n = &STRUCTURES[tier as usize - 1];
                    format!("Next: {} ({}) from sector {req}", n.name, n.size)
                }
                Some((tier, _, cost)) => {
                    let n = &STRUCTURES[tier as usize - 1];
                    format!("Upgrade to {} ({}) ready in the Base tab: {}", n.name, n.size, fmt(cost.ceil()))
                }
            };
            set_text(&mut text, line);
        } else if undock {
            set_text(&mut text, format!("Undock ({:.0})", dock.auto.ceil().max(0.0)));
        }
    }

    // the structure itself, shaking and flushed red right after a hit
    let (art, img, node) = &mut *picture;
    art.sheet = Some(structure_sheet(s.structure, s.structure_damage));
    let shake = if dock.hit > 0.0 { (t * 55.0).sin() * 6.0 * dock.hit.min(1.0) } else { 0.0 };
    node.left = px(shake.round());
    img.color = if dock.hit > 0.0 {
        Color::srgb(1.0, 0.45, 0.4).mix(&Color::WHITE, 1.0 - dock.hit.min(1.0))
    } else if dock.flash > 0.0 {
        Color::srgb(1.0 + dock.flash * 2.0, 1.0 + dock.flash * 2.0, 1.0 + dock.flash * 2.0)
    } else {
        Color::WHITE
    };

    for (seg, mut node, mut bg) in &mut segments {
        let display = if seg.0 < def.max_damage { Display::Flex } else { Display::None };
        if node.display != display {
            node.display = display;
        }
        // damage fills from the right; the newest hit blinks
        let damaged = seg.0 >= def.max_damage - s.structure_damage;
        let newest = seg.0 == def.max_damage - s.structure_damage;
        bg.0 = if damaged {
            if newest && dock.hit > 0.0 && (t * 10.0) as i32 % 2 == 0 { WHITE } else { RED }
        } else if critical {
            // the last point left glows amber
            Color::srgb(1.0, 0.7, 0.25).mix(&WHITE, 0.25 * (t * 4.0).sin().abs())
        } else {
            GREEN
        };
    }
}

fn show_lines(
    game: Res<Game>,
    dock: Res<Dock>,
    mut buttons: Query<(&Action, &mut Node)>,
    mut products: Query<(&LineProduct, &mut Text, &mut TextColor), Without<LineOutput>>,
    mut outputs: Query<(&LineOutput, &mut Text), Without<LineProduct>>,
) {
    if !dock.open {
        return;
    }
    let s = &game.state;
    let lines = s.structure_lines();
    for (action, mut node) in &mut buttons {
        if let Action::Line(i) = action {
            let display = if *i < lines { Display::Flex } else { Display::None };
            if node.display != display {
                node.display = display;
            }
        }
    }
    for (p, mut text, mut color) in &mut products {
        let (t, c) = match s.lines[p.0] {
            Some(bp) => (BLUEPRINTS[bp].product.to_string(), WHITE),
            None => ("Idle".to_string(), DIM),
        };
        set_text(&mut text, t);
        color.0 = c;
    }
    for (o, mut text) in &mut outputs {
        let t = match s.lines[o.0] {
            Some(bp) => format!("+{}/s", fmt(s.blueprint_output(bp))),
            None => "Click to assign".to_string(),
        };
        set_text(&mut text, t);
    }
}

/// Step every structure image through its frames, swapping the sheet when it changes.
fn animate_structures(time: Res<Time>, art: Res<Art>, mut q: Query<(&mut StructureArt, &mut ImageNode, &mut Node)>) {
    let frame = (time.elapsed_secs() / 0.18) as usize % STRUCTURE_FRAMES;
    for (mut sa, mut img, mut node) in &mut q {
        let Some(sheet) = sa.sheet.clone() else { continue };
        if sa.shown.as_ref() != Some(&sheet) {
            let color = img.color;
            *img = art.ui_image(&sheet);
            img.color = color;
            let size = art.size(&sheet) * ART_SCALE;
            node.width = px(size.x);
            node.height = px(size.y);
            sa.shown = Some(sheet);
        }
        if let Some(atlas) = img.texture_atlas.as_mut()
            && atlas.index != frame
        {
            atlas.index = frame;
        }
    }
}

// ---------------------------------------------------------------------------
// HUD status and the wreck on the run-over screen
// ---------------------------------------------------------------------------

#[derive(Component)]
struct HudStructure;
#[derive(Component)]
struct HudPip(u32);

/// Structure icon and one pip per damage point, for the HUD's top right.
pub fn hud_status(p: &mut ChildSpawnerCommands, art: &Art) {
    p.spawn((Node { align_items: AlignItems::Center, column_gap: px(3), display: Display::None, ..default() }, HudStructure))
        .with_children(|p| {
            p.spawn(crate::ui::icon(art, "icon_structure", 24.0));
            for i in 0..MAX_PIPS {
                p.spawn((Node { width: px(6), height: px(14), ..default() }, BackgroundColor(GREEN), HudPip(i)));
            }
        });
}

fn hud_status_update(
    time: Res<Time>,
    game: Res<Game>,
    mut boxes: Single<&mut Node, (With<HudStructure>, Without<HudPip>)>,
    mut pips: Query<(&HudPip, &mut Node, &mut BackgroundColor), Without<HudStructure>>,
) {
    let s = &game.state;
    let display = if s.structure > 0 { Display::Flex } else { Display::None };
    if boxes.display != display {
        boxes.display = display;
    }
    let Some(def) = s.structure_def() else { return };
    let critical = s.structure_damage + 1 >= def.max_damage;
    for (pip, mut node, mut bg) in &mut pips {
        let display = if pip.0 < def.max_damage { Display::Flex } else { Display::None };
        if node.display != display {
            node.display = display;
        }
        let damaged = pip.0 >= def.max_damage - s.structure_damage;
        bg.0 = if damaged {
            RED
        } else if critical {
            Color::srgb(1.0, 0.7, 0.25).mix(&WHITE, 0.25 * (time.elapsed_secs() * 4.0).sin().abs())
        } else {
            GREEN
        };
    }
}

#[derive(Component)]
struct DeathWreck;

/// Slot on the run-over screen for the wreck of a structure that fell with the flagship.
pub fn death_wreck(p: &mut ChildSpawnerCommands, art: &Art) {
    p.spawn((art.ui_image(&structure_sheet(1, 0)), Node { display: Display::None, ..default() }, StructureArt::default(), DeathWreck));
}

fn death_wreck_update(death: Res<Death>, mut q: Single<(&mut StructureArt, &mut Node), With<DeathWreck>>) {
    let (art, node) = &mut *q;
    let display = if death.structure > 0 { Display::Flex } else { Display::None };
    if node.display != display {
        node.display = display;
    }
    if death.structure > 0 {
        let tier = death.structure;
        art.sheet = Some(structure_sheet(tier, STRUCTURES[tier as usize - 1].max_damage));
    }
}
