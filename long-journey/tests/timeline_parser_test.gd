extends GdUnitTestSuite


func _process_text(text: String) -> DialogicTimeline:
	var timeline := DialogicTimeline.new()
	timeline.from_text(text)
	timeline.process()
	return timeline


func _end_branch_indices(timeline: DialogicTimeline) -> Array[int]:
	var indices: Array[int] = []
	for index in timeline.events.size():
		if timeline.events[index] is DialogicEndBranchEvent:
			indices.append(index)
	return indices


func test_trailing_space_indentation_closes_each_open_level_once() -> void:
	var timeline := _process_text("- first\n    - second\n        jump target\n")
	assert_array(_end_branch_indices(timeline)).is_equal([3, 4])


func test_trailing_tab_indentation_closes_open_level_once() -> void:
	var timeline := _process_text("- first\n\tjump target\n")
	assert_array(_end_branch_indices(timeline)).is_equal([2])


func test_project_timeline_ending_inside_choice_has_single_end_branch() -> void:
	var timeline := load("res://timelines/00_start.dtl") as DialogicTimeline
	assert_object(timeline).is_not_null()
	timeline.process()
	assert_array(_end_branch_indices(timeline)).is_equal([timeline.events.size() - 1])


func test_shiling_remaining_variable_is_declared_and_calculated() -> void:
	var timeline := load("res://timelines/05_4shiling.dtl") as DialogicTimeline
	assert_object(timeline).is_not_null()
	timeline.process()
	var variable_event := timeline.events[0] as DialogicVariableEvent
	assert_object(variable_event).is_not_null()
	assert_str(variable_event.name).is_equal("remaining")
	assert_bool(Dialogic.VAR.has(variable_event.name)).is_true()

	var original_flower = Dialogic.VAR.get_variable("flower")
	Dialogic.VAR.set_variable("flower", 2)
	variable_event.execute(Dialogic)
	await get_tree().process_frame
	assert_float(float(Dialogic.VAR.get_variable("remaining"))).is_equal(3.0)
	Dialogic.VAR.set_variable("flower", original_flower)


func test_luyuan_name_input_stores_player_name() -> void:
	var timeline := load("res://timelines/06_luyuan.dtl") as DialogicTimeline
	assert_object(timeline).is_not_null()
	timeline.process()

	var input: DialogicTextInputEvent
	var greeting: DialogicTextEvent
	var found_location := false
	var jump_targets: PackedStringArray = []
	for event in timeline.events:
		if event is DialogicTextEvent and event._translation_id == "lj_06_luyuan_000":
			found_location = true
			assert_str(event.text).is_equal("[color=#696969][i]※当前位置  露园※[/i][/color]")
		elif event is DialogicTextInputEvent and input == null:
			input = event
		elif input != null and greeting == null and event is DialogicTextEvent:
			greeting = event
		elif event is DialogicJumpEvent:
			jump_targets.append(event.timeline_identifier)

	assert_bool(found_location).is_true()
	assert_object(input).is_not_null()
	assert_str(input.text).is_equal("如果我是王，我叫做：")
	assert_str(input.variable).is_equal("player_name")
	assert_str(input.placeholder).is_equal("输入名字")
	assert_str(input.default).is_empty()
	assert_bool(input.allow_empty).is_true()
	assert_object(greeting).is_not_null()
	assert_str(greeting.text).is_equal("我是{player_name}")
	assert_bool(jump_targets.has("07_maze_entry")).is_true()
	assert_bool(jump_targets.has("03_crossroads")).is_true()

	var original_name = Dialogic.VAR.get_variable("player_name")
	input.execute(Dialogic)
	await get_tree().process_frame
	Dialogic.TextInput.input_confirmed.emit("海临")
	await get_tree().process_frame
	assert_str(str(Dialogic.VAR.get_variable("player_name"))).is_equal("海临")
	assert_str(GameState.player_name).is_equal("海临")

	input.execute(Dialogic)
	await get_tree().process_frame
	Dialogic.TextInput.input_confirmed.emit("")
	await get_tree().process_frame
	assert_str(str(Dialogic.VAR.get_variable("player_name"))).is_empty()
	assert_str(GameState.player_name).is_empty()
	assert_str(Localization.player_name("")).is_equal(Localization.text("player.default_name"))
	GameState.set_var("player_name", original_name)


func test_maze_timelines_show_luyuan_as_current_location() -> void:
	for timeline_id in ["07_maze_entry", "07_maze_right", "07_1-1"]:
		var timeline := load("res://timelines/%s.dtl" % timeline_id) as DialogicTimeline
		assert_object(timeline).is_not_null()
		timeline.process()
		var found_location := false
		for event in timeline.events:
			if event is DialogicTextEvent and String(event.text).contains("※当前位置"):
				found_location = true
				assert_str(event.text).is_equal("[color=#696969][i]※当前位置  露园※[/i][/color]")
		assert_bool(found_location).override_failure_message("Missing current location label: " + timeline_id).is_true()


func test_ward_gate_checks_flowers_before_blocking() -> void:
	var timeline := load("res://timelines/02_ward.dtl") as DialogicTimeline
	assert_object(timeline).is_not_null()
	timeline.process()
	var conditions: Array[DialogicConditionEvent] = []
	for event in timeline.events:
		if event is DialogicConditionEvent:
			conditions.append(event)
	assert_int(conditions.size()).is_equal(3)
	assert_int(conditions[0].condition_type).is_equal(DialogicConditionEvent.ConditionTypes.IF)
	assert_str(conditions[0].condition).is_equal("{hualan} and {flower} >= 5")
	assert_int(conditions[1].condition_type).is_equal(DialogicConditionEvent.ConditionTypes.ELIF)
	assert_str(conditions[1].condition).is_equal("{flower} >= 5")
	assert_int(conditions[2].condition_type).is_equal(DialogicConditionEvent.ConditionTypes.ELSE)

	var original_flower = Dialogic.VAR.get_variable("flower")
	var original_hualan = Dialogic.VAR.get_variable("hualan")
	SaveManager._loading = true
	await _assert_ward_branch(0, false, "没带花别进去", "回医院楼下")
	await _assert_ward_branch(5, false, "乱七八糟的拿在手里", "进入病房")
	await _assert_ward_branch(5, true, "我再次来到住院部楼下", "进入病房")
	await Dialogic.end_timeline(true)
	GameState.set_var("flower", original_flower)
	GameState.set_var("hualan", original_hualan)
	SaveManager._loading = false


func _assert_ward_branch(flower: int, hualan: bool, expected_text: String, expected_choice: String) -> void:
	await Dialogic.end_timeline(true)
	GameState.set_var("flower", flower)
	GameState.set_var("hualan", hualan)
	Dialogic.start("02_ward")
	var seen_text := ""
	var seen_choice := ""
	for _frame in 240:
		if Dialogic.current_state == Dialogic.States.REVEALING_TEXT:
			Dialogic.Text.skip_text_reveal()
		elif Dialogic.current_state == Dialogic.States.IDLE:
			Dialogic.Inputs.dialogic_action.emit()
		if not Localization.dialogue.is_empty():
			seen_text += Localization.render_record(Localization.dialogue)
		if Dialogic.current_state == Dialogic.States.AWAITING_CHOICE:
			var choices: Array = Dialogic.Choices.last_question_info.get("choices", [])
			if not choices.is_empty():
				seen_choice = str(choices[0].get("text", ""))
			break
		await get_tree().process_frame
	assert_str(seen_text).contains(expected_text)
	assert_str(seen_choice).is_equal(expected_choice)
	await Dialogic.end_timeline(true)


func test_paid_choices_require_enough_money() -> void:
	var paid_choices := [
		{"timeline": "03_crossroads", "text": "乘车去狮岭（车费 2 元）", "cost": 2},
		{"timeline": "03_crossroads", "text": "乘车去露园（车费 2 元）", "cost": 2},
		{"timeline": "06_luyuan", "text": "买票进园（4元）", "cost": 4},
		{"timeline": "05_4shiling", "text": "乘车回十字路口（车费2元）", "cost": 2},
		{"timeline": "07_5-2", "text": "乘车去十字路口（车费2元）", "cost": 2},
	]
	for expected in paid_choices:
		var timeline := load("res://timelines/%s.dtl" % expected["timeline"]) as DialogicTimeline
		assert_object(timeline).override_failure_message("Missing timeline: " + str(expected["timeline"])).is_not_null()
		timeline.process()
		var choice := _find_choice(timeline, str(expected["text"]))
		assert_object(choice).override_failure_message("Missing paid choice: %s / %s" % [expected["timeline"], expected["text"]]).is_not_null()
		assert_str(choice.condition).is_empty()
		assert_int(_choice_money_cost(timeline, choice)).is_equal(int(expected["cost"]))
		assert_bool(_choice_offers_walk_back_when_broke(timeline, choice, int(expected["cost"]))).override_failure_message(
			"Paid choice does not offer 走路回去 after 钱不够了: %s / %s" % [expected["timeline"], expected["text"]]
		).is_true()


func test_crossroads_bus_choices_show_not_enough_money() -> void:
	var original_money = GameState.get_var("money")
	var original_visits = GameState.get_var("visit_huadian")
	SaveManager._loading = true
	await Dialogic.end_timeline(true)
	GameState.set_var("visit_huadian", 0)
	GameState.set_var("money", 1)
	var poor_choices := await _collect_choices("03_crossroads")
	_assert_choices(poor_choices, [
		{"text": "走去花店", "disabled": false},
		{"text": "乘车去狮岭（车费 2 元）", "disabled": false},
		{"text": "乘车去露园（车费 2 元）", "disabled": false},
		{"text": "回医院", "disabled": false},
	])
	await _assert_broke_choice_offers_walk_back(poor_choices, 1, "03_crossroads")
	await Dialogic.end_timeline(true)
	GameState.set_var("money", 1)
	poor_choices = await _collect_choices("03_crossroads")
	await _assert_broke_choice_offers_walk_back(poor_choices, 2, "03_crossroads")
	await Dialogic.end_timeline(true)
	GameState.set_var("money", 2)
	var enough_choices := await _collect_choices("03_crossroads")
	_assert_choices(enough_choices, [
		{"text": "走去花店", "disabled": false},
		{"text": "乘车去狮岭（车费 2 元）", "disabled": false},
		{"text": "乘车去露园（车费 2 元）", "disabled": false},
		{"text": "回医院", "disabled": false},
	])
	await Dialogic.end_timeline(true)
	GameState.set_var("money", original_money)
	GameState.set_var("visit_huadian", original_visits)
	SaveManager._loading = false


func test_return_trips_block_when_money_is_short() -> void:
	var original_money = GameState.get_var("money")
	var original_flower = GameState.get_var("flower")
	var original_visits = GameState.get_var("visit_shiling")
	SaveManager._loading = true
	await Dialogic.end_timeline(true)
	GameState.set_var("flower", 2)
	GameState.set_var("visit_shiling", 2)
	GameState.set_var("money", 1)
	await _assert_return_trip_blocked("05_4shiling", "乘车回十字路口（车费2元）")
	await _assert_return_trip_blocked("07_5-2", "乘车去十字路口（车费2元）")
	GameState.set_var("money", 2)
	var paid_choices := await _collect_choices("05_4shiling")
	_assert_choices(paid_choices, [{"text": "乘车回十字路口（车费2元）", "disabled": false}])
	await Dialogic.end_timeline(true)
	GameState.set_var("money", original_money)
	GameState.set_var("flower", original_flower)
	GameState.set_var("visit_shiling", original_visits)
	SaveManager._loading = false


func test_repeat_visits_close_luyuan_and_shiling() -> void:
	var original_luyuan = GameState.get_var("visit_luyuan")
	var original_shiling = GameState.get_var("visit_shiling")
	SaveManager._loading = true
	await Dialogic.end_timeline(true)
	await _assert_repeat_visit_returns_to_crossroads(
		"06_luyuan", "visit_luyuan", 2, "有点晚了，露园关门了。"
	)
	await _assert_repeat_visit_returns_to_crossroads(
		"06_luyuan", "visit_luyuan", 3, "有点晚了，露园关门了。"
	)
	await _assert_repeat_visit_returns_to_crossroads(
		"05_shiling", "visit_shiling", 2, "红灯侵蚀整座山丘，一个人都没有。"
	)
	await _assert_repeat_visit_returns_to_crossroads(
		"05_shiling", "visit_shiling", 3, "红灯侵蚀整座山丘，一个人都没有。"
	)
	GameState.set_var("visit_luyuan", 1)
	var first_luyuan := await _collect_choices_after_input("06_luyuan")
	_assert_choices(first_luyuan, [
		{"text": "买票进园（4元）", "disabled": false},
		{"text": "现在先不去，回到十字路口", "disabled": false},
	])
	await Dialogic.end_timeline(true)
	GameState.set_var("visit_shiling", 1)
	var first_shiling := await _collect_choices("05_shiling")
	_assert_choices(first_shiling, [{"text": "开始找花", "disabled": false}])
	await Dialogic.end_timeline(true)
	GameState.set_var("visit_luyuan", original_luyuan)
	GameState.set_var("visit_shiling", original_shiling)
	SaveManager._loading = false


func _assert_repeat_visit_returns_to_crossroads(
		timeline_id: String, visit_var: String, visit_count: int, expected_text: String
) -> void:
	await Dialogic.end_timeline(true)
	GameState.set_var(visit_var, visit_count)
	var choices := await _collect_choices_and_text(timeline_id, expected_text)
	_assert_choices(choices, [{"text": "回十字路口", "disabled": false}])
	Dialogic.Choices._choice_blocker.stop()
	Dialogic.Choices._on_choice_selected(choices[0])
	var jumped := false
	for _frame in 180:
		if Dialogic.current_timeline != null and Dialogic.current_timeline.resource_path.get_file().get_basename() == "03_crossroads":
			jumped = true
			break
		await get_tree().process_frame
	assert_bool(jumped).override_failure_message(
		"回十字路口 did not jump to 03_crossroads from %s visit %d" % [timeline_id, visit_count]
	).is_true()
	await Dialogic.end_timeline(true)


func _collect_choices_and_text(timeline_id: String, expected_text: String) -> Array:
	Dialogic.start(timeline_id)
	var seen_text := ""
	for _frame in 360:
		if Dialogic.current_state == Dialogic.States.REVEALING_TEXT:
			Dialogic.Text.skip_text_reveal()
		elif Dialogic.current_state == Dialogic.States.IDLE:
			Dialogic.Inputs.dialogic_action.emit()
		if not Localization.dialogue.is_empty():
			seen_text += Localization.render_record(Localization.dialogue)
		if Dialogic.current_state == Dialogic.States.AWAITING_CHOICE:
			assert_bool(seen_text.contains(expected_text)).override_failure_message(
				"Did not show '%s' in %s" % [expected_text, timeline_id]
			).is_true()
			return Dialogic.Choices.last_question_info.get("choices", [])
		await get_tree().process_frame
	assert_bool(false).override_failure_message("Timeline did not reach choices: " + timeline_id).is_true()
	return []


func _collect_choices_after_input(timeline_id: String) -> Array:
	Dialogic.start(timeline_id)
	for _frame in 480:
		if Dialogic.current_state == Dialogic.States.REVEALING_TEXT:
			Dialogic.Text.skip_text_reveal()
		elif Dialogic.current_state == Dialogic.States.IDLE:
			Dialogic.Inputs.dialogic_action.emit()
		elif Dialogic.current_state == Dialogic.States.WAITING:
			var event: DialogicEvent = Dialogic.current_timeline_events[Dialogic.current_event_idx]
			if event is DialogicTextInputEvent:
				Dialogic.TextInput.input_confirmed.emit("海临")
		elif Dialogic.current_state == Dialogic.States.AWAITING_CHOICE:
			return Dialogic.Choices.last_question_info.get("choices", [])
		await get_tree().process_frame
	assert_bool(false).override_failure_message("Timeline did not reach choices: " + timeline_id).is_true()
	return []


func _find_choice(timeline: DialogicTimeline, text: String) -> DialogicChoiceEvent:
	for event in timeline.events:
		if event is DialogicChoiceEvent and (event as DialogicChoiceEvent).text == text:
			return event
	return null


func _choice_money_cost(timeline: DialogicTimeline, choice: DialogicChoiceEvent) -> int:
	var start := timeline.events.find(choice)
	assert_int(start).is_greater_equal(0)
	for index in range(start + 1, timeline.events.size()):
		var event: DialogicEvent = timeline.events[index]
		if event is DialogicChoiceEvent:
			break
		if event is DialogicVariableEvent:
			var variable_event := event as DialogicVariableEvent
			if variable_event.name == "money" and variable_event.operation == DialogicVariableEvent.Operations.SUBSTRACT:
				return int(variable_event.value)
	return -1


func _choice_offers_walk_back_when_broke(timeline: DialogicTimeline, choice: DialogicChoiceEvent, cost: int) -> bool:
	var start := timeline.events.find(choice)
	var saw_money_check := false
	var saw_not_enough := false
	for index in range(start + 1, timeline.events.size()):
		var event: DialogicEvent = timeline.events[index]
		if event is DialogicConditionEvent and (event as DialogicConditionEvent).condition == "{money} >= %d" % cost:
			saw_money_check = true
		if event is DialogicTextEvent and (event as DialogicTextEvent).text == "钱不够了":
			saw_not_enough = true
		if event is DialogicChoiceEvent and (event as DialogicChoiceEvent).text == "走路回去":
			return saw_money_check and saw_not_enough and _choice_jumps_to(timeline, event as DialogicChoiceEvent, "12_broken")
		if event is DialogicChoiceEvent and event != choice and (event as DialogicChoiceEvent).text != "走路回去":
			break
	return false


func _choice_jumps_to(timeline: DialogicTimeline, choice: DialogicChoiceEvent, timeline_id: String) -> bool:
	var start := timeline.events.find(choice)
	for index in range(start + 1, timeline.events.size()):
		var event: DialogicEvent = timeline.events[index]
		if event is DialogicChoiceEvent or event is DialogicEndBranchEvent:
			break
		if event is DialogicJumpEvent and (event as DialogicJumpEvent).timeline_identifier == timeline_id:
			return true
	return false


func _assert_return_trip_blocked(timeline_id: String, choice_text: String) -> void:
	await Dialogic.end_timeline(true)
	var choices := await _collect_choices(timeline_id)
	_assert_choices(choices, [{"text": choice_text, "disabled": false}])
	await _assert_broke_choice_offers_walk_back(choices, 0, timeline_id)
	await Dialogic.end_timeline(true)


func _assert_broke_choice_offers_walk_back(choices: Array, choice_index: int, timeline_id: String) -> void:
	var money_before := int(GameState.get_var("money"))
	Dialogic.Choices._choice_blocker.stop()
	Dialogic.Choices._on_choice_selected(choices[choice_index])
	var seen_text := ""
	var walk_choices: Array = []
	for _frame in 360:
		if Dialogic.current_state == Dialogic.States.REVEALING_TEXT:
			Dialogic.Text.skip_text_reveal()
		elif Dialogic.current_state == Dialogic.States.IDLE:
			Dialogic.Inputs.dialogic_action.emit()
		if not Localization.dialogue.is_empty():
			seen_text += Localization.render_record(Localization.dialogue)
		if seen_text.contains("钱不够了") and Dialogic.current_state == Dialogic.States.AWAITING_CHOICE:
			walk_choices = Dialogic.Choices.last_question_info.get("choices", [])
			break
		await get_tree().process_frame
	assert_bool(seen_text.contains("钱不够了")).override_failure_message("Did not show 钱不够了: " + timeline_id).is_true()
	_assert_choices(walk_choices, [{"text": "走路回去", "disabled": false}])
	assert_int(int(GameState.get_var("money"))).is_equal(money_before)
	Dialogic.Choices._choice_blocker.stop()
	Dialogic.Choices._on_choice_selected(walk_choices[0])
	var jumped := false
	for _frame in 180:
		if Dialogic.current_timeline != null and Dialogic.current_timeline.resource_path.get_file().get_basename() == "12_broken":
			jumped = true
			break
		await get_tree().process_frame
	assert_bool(jumped).override_failure_message("走路回去 did not jump to 12_broken from " + timeline_id).is_true()


func _collect_choices(timeline_id: String) -> Array:
	Dialogic.start(timeline_id)
	for _frame in 360:
		if Dialogic.current_state == Dialogic.States.REVEALING_TEXT:
			Dialogic.Text.skip_text_reveal()
		elif Dialogic.current_state == Dialogic.States.IDLE:
			Dialogic.Inputs.dialogic_action.emit()
		if Dialogic.current_state == Dialogic.States.AWAITING_CHOICE:
			return Dialogic.Choices.last_question_info.get("choices", [])
		await get_tree().process_frame
	return []


func _assert_choices(choices: Array, expected: Array) -> void:
	assert_int(choices.size()).is_equal(expected.size())
	for index in expected.size():
		assert_str(str(choices[index].get("text", ""))).is_equal(str(expected[index]["text"]))
		assert_bool(bool(choices[index].get("disabled", false))).is_equal(bool(expected[index]["disabled"]))
