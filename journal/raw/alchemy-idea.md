Alchemy:

* We already have consumables but I want to add an alchemy mechanic to make potions and poisons
* Part of this will overhaul how potion consumables work as well
* I don't want to overload the player with alchemy loot if they arent doing it, so I want to make a little go a long way
* Higher level potions can be used more
* There are different levels of crafting gear
* Maybe 2 pieces of gear
  * Muddler increases potency
  * Distiller increases uses
  * Names can be workshopped lol
  * Need muddler to craft and distiller is bonus equipment
* Ingredients have 3 effects
* Need to match 2 effects to create a potion with that effect
* There are 3 crafting slots in the UI
* Poisons can be applied to weapons but not unarmed by default
* Poisons are applied during battle
* Ingredients are part of loot tables
* Potion quality is driven by luck
* Effect Quality = Base Quality * Muddler Quality * (1 + LCK/200)
* Effect uses = Base uses * Distiller Quality * (1 + LCK/400)
* For mixed effects we take the lowest uses by default
* If a potion has a positive and negative effect it's rendered inert
  * Maybe block the player from actually crafting it with a warning

Potion Apparatus Qualities


| Quality   | Muddler | Distiller |
| --------- | ------- | --------- |
| Basic     | 0.75    | 0.75      |
| Good      | 1.0     | 1.0       |
| Exquisite | 1.5     | 1.5       |
| Master    | 2.0     | 2.0       |

* Assume non player potions are made with 50 LCK and Good quality gear
* Explosives will be replaced with splash poisons. 
  * This will be done using a specific ingredient with the poison. Maybe something like flash powder?
  * I.e. Nightshade + deathcap + flashpowder = poison AOE throwable. 
* Potions and poisons can have multiple uses because its a big bottle. So multiple swigs/applications. Explosives can be a bundle of small vials. Effectively the same in function, I'm just talking about the in game representation.
* The player doesn't have to stock up on bottles.
