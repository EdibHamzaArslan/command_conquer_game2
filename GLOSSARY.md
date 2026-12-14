# Game

An original real-time strategy game: a near-future conflict where players build a base, run an economy, and field an army to destroy the opponent.

## Language

**Faction**:
A playable side with its own identity, roster, and look.
_Avoid_: Army, race, nation, team

**Skirmish**:
A single match on one map between the player and one or more AI opponents, outside any campaign.
_Avoid_: Game, battle, mission

**Side**:
A participant in a Skirmish (the human or an AI) that owns Entities and plays one Faction.
_Avoid_: Player, team, army

**Mirror match**:
A Skirmish in which both Sides play the same Faction.

**Defeat**:
The end of a Skirmish for a Side: it owns no Structures left on the map, or it surrenders. The other Side wins.
_Avoid_: Elimination, game over, loss

**Entity**:
Anything on the map that belongs to a Side: either a Unit or a Structure.
_Avoid_: Object, actor, thing

**Unit**:
An Entity that moves and takes orders, such as a tank, infantry, or harvester.
_Avoid_: Troop, soldier (as a general term)

**Squad**:
An infantry Unit drawn as several soldiers that acts, takes damage and dies as one Unit.
_Avoid_: Soldier, trooper (as a Unit)

**Structure**:
An Entity fixed in place on the map, such as an HQ, factory, or turret.
_Avoid_: Building (as a noun), base piece

**Supply**:
The single resource a Side spends to build Units and Structures.
_Avoid_: Credits, money, funds, resources

**Supply cache**:
A fixed spot on the map holding Supply that gatherer Units load from. It belongs to no Side, so it is not an Entity.
_Avoid_: Deposit, field, node, mine

**Build menu**:
The Command Post's list from which a Side builds Structures, one at a time. A finished Structure waits there, Ready, until the Side places it.
_Avoid_: Sidebar, construction queue, build bar

**Footprint**:
The rectangle of 2 m grid cells a Structure covers. Structures never rotate. Placement, Vision and range to a Structure are all measured against it.
_Avoid_: Base, tile, plot

**Placement mode**:
The state in which a Side's Ready Structure follows the cursor as a ghost Footprint, green where it may go and red where not, until it is placed or the mode is left.
_Avoid_: Build mode, construction mode

**Production queue**:
A producing Structure's own line of Units being made, paid in full when queued and brought out one at a time at the producer's exit.
_Avoid_: Build queue, training queue

**Prerequisite**:
A Structure a Side must currently own before it can build a given Unit or Structure. Losing the last one locks that item again.
_Avoid_: Requirement, tech requirement, unlock

**Unit cap**:
The most Units a Side may have at once, the same for every Side; nothing raises it. Units queued at its producers count against it as well as Units on the map.
_Avoid_: Population, supply limit, pop cap

**Build radius**:
The distance from a Side's existing Structures within which it may place a new Structure. Every Structure extends it.
_Avoid_: Build range, base area, territory

**Weapon**:
The single means of attack an armed Entity has. It deals one Damage type at a range. Unarmed Entities have none.
_Avoid_: Gun, attack (as a noun)

**Damage type**:
The kind of harm a Weapon deals, which decides how effective it is against each Armour class.

**Armour class**:
The category of protection every Entity has, which decides how much each Damage type hurts it.
_Avoid_: Armor, armor type, defence type

**Vision**:
The ground a Side currently sees: the union of its Entities' vision ranges. A Side can act only on enemies in its Vision.
_Avoid_: Sight, line of sight, LOS

**Shroud**:
Ground a Side has never seen.
_Avoid_: Black fog, unexplored fog

**Fog**:
Ground a Side has seen before but does not see now. Once seen, ground never returns to Shroud.
_Avoid_: Fog of war (as a state of ground)

**Ghost**:
The last-known image of an enemy Structure under Fog, shown to a Side but never acted on. It stays until the Side sees that ground again.
_Avoid_: Memory, remembered building, snapshot

**Order**:
An instruction a Side gives its Units, such as move, attack, Attack-move, gather or stop. A Unit carries out one Order at a time. The one armed Structure, the turret, also takes attack Orders; no other Structure takes Orders.
_Avoid_: Command, action

**Attack-move**:
An order to move to a point while engaging any enemy met on the way, then carry on to the point.
_Avoid_: A-move, aggressive move

**Leash**:
The limit on an idle Unit's chase: past a set distance from the spot where it last came to rest, it drops its target and walks back to that spot.
_Avoid_: Tether, guard radius

**Splash**:
Damage a Weapon also deals, in full, to every enemy within a radius of where its shot lands. Only some Weapons have it.
_Avoid_: Area damage, AoE

**Wave**:
A group of an AI Side's Units sent together to attack.
_Avoid_: Push, rush, assault

**Control group**:
A numbered set of a Side's Units (1–9) that the player saves and recalls with one key.
_Avoid_: Hotkey group, squad (a Squad is one Unit)

**Formation**:
The arrangement a group of Units takes at the end of a shared move Order: a grid facing the direction of travel.
_Avoid_: Group shape, spread

**Lane**:
One of the map's three routes between the two bases, kept apart by impassable walls and rocks: north, centre and south.
_Avoid_: Path, corridor, route (as a map feature)
