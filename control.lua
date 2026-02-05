local function get_blueprint_to_read(player)
    local current = nil

    -- 1. Acquisition
    if player.cursor_stack and player.cursor_stack.valid_for_read then
        current = player.cursor_stack
    elseif player.cursor_record then
        current = player.cursor_record
    elseif player.cursor_ghost and player.cursor_ghost.valid_for_read then
        current = player.cursor_ghost
    end

    -- 2. The Universal Drill-Down
    local safety = 0
    while current and safety < 20 do -- Safety counter to prevent game freeze
        safety = safety + 1
        
        -- Case: Item Stack
        if current.object_name == "LuaItemStack" then
            if current.is_blueprint_book then
                local inv = current.get_inventory(defines.inventory.item_main)
                local active = inv and inv[current.active_index]
                if active and active.valid_for_read then
                    current = active
                else
                    return nil -- Empty slot in book
                end
            elseif current.is_blueprint then
                return current -- Found it!
            else
                -- It's an Upgrade Planner, Deconstruction Planner, or Steel
                return nil 
            end

        -- Case: Record
        elseif current.object_name == "LuaRecord" then
            if current.type == "blueprint-book" then
                current = current.get_selected_record(player)
                if not current then return nil end
            elseif current.type == "blueprint" then
                return current -- Found it!
            else
                -- It's a library Upgrade Planner or a folder
                return nil
            end

        -- Case: Ghost
        elseif current.is_blueprint then
            return current
        else
            break
        end
    end

    return nil
end

local function process_blueprint(player)

    local blueprint = get_blueprint_to_read(player)
    
    -- Check if player is holding a blueprint
    if not blueprint then
        player.print("Hold a blueprint or book in your hand first!")
        return
    end

    -- 1. Consolidate Item Counts
    local requirements = {}

    -- GET COSTS (Buildings/Rails/Tiles/Quality)
    local costs = blueprint.cost_to_build
    if costs then
        for _, cost in pairs(costs) do
            local q = cost.quality or "normal"
            requirements[cost.name] = requirements[cost.name] or {}
            requirements[cost.name][q] = (requirements[cost.name][q] or 0) + cost.count
        end
    end

    -- get modules
    local entities = blueprint.get_blueprint_entities()
    if entities then
        for _, e in pairs(entities) do
            if e.items then
                -- In 2.0, e.items is an array of tables
                for _, item_data in pairs(e.items) do
                    -- item_data format: {id = {name = "...", quality = "..."}, count = ...}
                    local m_name = item_data.id.name
                    local m_quality = item_data.id.quality or "normal"
                    local m_count = item_data.count
                    
                    if m_name and m_count then
                        requirements[m_name] = requirements[m_name] or {}
                        requirements[m_name][m_quality] = (requirements[m_name][m_quality] or 0) + m_count
                    end
                end
            end
        end
    end

    -- player.print("final requirements")
    -- player.print(serpent.block(requirements))

    -- 2. Create the Logistic Section
    local character = player.character
    if not character then 
        player.print("No character found. Are you in Remote View?")
        return 
    end

    local point = character.get_requester_point()
    if not point then
        player.print("No requester point found. Make sure Logistics is researched and Personal Logistics is enabled in your character GUI!")
        return
    end
    if point then
        -- Create a new section
        local blueprint_name = "Design"
        if blueprint.object_name ~= "LuaRecord" and blueprint.label then
            blueprint_name = blueprint.label
        elseif blueprint.object_name == "LuaRecord" then
            blueprint_name = player.name .. "'s Library BP"
        end

        local section_name = "Blueprint: " .. blueprint_name
        local section = point.add_section(section_name)

        local should_be_active = settings.get_player_settings(player)["bp-logistics-default-active"].value
        section.active = should_be_active
        
        -- Convert our requirements into the 2.0 Filter format
        local filters = {}
        for item_name, qualities in pairs(requirements) do
            for q_name, count in pairs(qualities) do
                table.insert(filters, {
                    value = {type = "item", name = item_name, quality = q_name},
                    min = count
                })
            end
        end
        
        -- Bulk apply the filters to the section
        section.filters = filters
        if should_be_active then
            player.print("Request group '" .. section_name .. "' created and Activated.")
        else
            player.print("Request group '" .. section_name .. "' created. (Section OFF by Default)")
        end
    end
end

-- Listen for the Shortcut Click
script.on_event(defines.events.on_lua_shortcut, function(event)
    if event.prototype_name == "br-request-shortcut" then
        process_blueprint(game.get_player(event.player_index))
    end
end)

-- Listen for the Hotkey (Shift + G)
script.on_event("br-request-hotkey", function(event)
    process_blueprint(game.get_player(event.player_index))
end)

