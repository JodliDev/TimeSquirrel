"use strict";

const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

/** [hours] were tracked and [tasks] were done before the first week of the demo */
const PROJECTS = {
	web: { name: "Website", color: "#E8742B", hours: 186.5, tasks: { done: 9, total: 24 } },
	team: { name: "Team meeting", color: "#3D7DD8", hours: 42.25, tasks: { done: 3, total: 6 } },
	writing: { name: "Writing", color: "#7B5EA7", hours: 97.75, tasks: { done: 6, total: 14 } },
	support: { name: "Support", color: "#2A9D8F", hours: 58.5, tasks: { done: 11, total: 15 } },
};

// ---------- Hero: plan vs. actual, flowing into the plan flow chart ----------
//
// Every loop shows one week: the plan fades in and the recordings grow over it. Meanwhile, the wide flow chart below
// the hero shows where the planned time went, like PlanFlowCard of the app: planned projects (left) flow into the
// projects that were actually tracked (right), plus "Unplanned time" and "Not tracked". It grows together with the
// recordings, and older weeks slowly fade out of it. While recordings grow, they reveal small task items, some of which
// get checked off. Below the calendar, every project shows its tracked hours and task progress, like the project list
// of the app. All of it runs on one clock that only advances while the demo is on screen.

/** First and last hour shown in the calendar of the demo */
const DAY_START = 10;
const DAY_END = 15;
/** Height of an hour in the calendar of the demo in pixels */
const HOUR_HEIGHT = 40;
/** Every how many hours the calendar shows a time label */
const HOUR_LABEL_STEP = 1;
const DAYS = ["Mon", "Tue", "Wed", "Thu", "Fri"];
const PROJECT_KEYS = Object.keys(PROJECTS);
const FIRST_WEEK_NUMBER = 48;

/**
 * The first week: [day, start, end, project], with start and end in hours after [DAY_START],
 * so it adapts when the shown hours are changed (blocks are cut off at [DAY_END])
 */
const FIRST_WEEK = toDayHours({
	planned: [
		[0, 0, 2, "web"], [0, 2.5, 3.5, "team"], [0, 4, 6, "writing"],
		[1, 0.5, 3, "web"], [1, 4, 5, "support"],
		[2, 0, 1.5, "team"], [2, 2, 4, "web"], [2, 4.5, 6, "web"],
		[3, 0, 2.5, "writing"], [3, 3, 4, "team"], [3, 4.5, 6, "support"],
		[4, 0, 3, "web"],
	],
	// What really happened: mostly on plan, but with late starts, overruns, a switch of project and unplanned work
	actual: [
		[0, 0.25, 2.25, "web"], [0, 2.5, 3.75, "team"], [0, 4.25, 5.75, "writing"],
		[1, 0.5, 2.75, "web"], [1, 2.75, 3.5, "team"], [1, 4, 5.25, "support"],
		[2, 0.25, 1.5, "team"], [2, 2, 4.25, "web"], [2, 4.5, 6, "support"],
		[3, 0.25, 2.5, "writing"], [3, 3, 4.5, "team"], [3, 4.75, 5.75, "support"],
		[4, 0, 2.75, "web"], [4, 3.5, 4.5, "web"],
	],
});

/** Converts the hours of [week] from hours after [DAY_START] to hours of the day */
function toDayHours(week) {
	const convert = (blocks) => blocks
		.map(([day, start, end, project]) => [day, DAY_START + start, Math.min(DAY_END, DAY_START + end), project])
		.filter(([, start, end]) => start < end);
	return { planned: convert(week.planned), actual: convert(week.actual) };
}

/** Durations of the animation phases in seconds */
const TIMING = {
	plannedFadeIn: 0.45,
	plannedStagger: 0.08,
	beforeRecording: 0.6,
	/** Time that an hour of recorded time needs to grow */
	secondsPerHour: 0.22,
	hold: 1.6,
	fadeOut: 0.5,
	afterFadeOut: 0.3,
};

/** Hours of a recording per task item that it shows */
const HOURS_PER_TASK = 0.66;
const MAX_TASKS_PER_RECORDING = 4;
/** Chance that a task item of a recording is checked off */
const TASK_DONE_CHANCE = 0.6;
/** New tasks are added to a project at the start of a week while fewer are open */
const MIN_OPEN_TASKS = 3;
const TASKS_ADDED = 5;

const PLAN_FLOW = {
	height: 150,
	nodeGap: 6,
	/** How much of the previous weeks remains in the chart when a new week starts */
	decay: 0.55,
	/** Weeks that are already in the chart when the page loads */
	historyWeeks: 4,
	/** How fast the shown values move towards the real ones (per second) */
	easing: 5,
	/** Hours below which a node fades out and its gap shrinks */
	fadeHours: 0.75,
};
/** Nodes of the plan flow chart: the projects on both sides, then "Unplanned time" (left) and "Not tracked" (right) */
const OTHER_NODE = PROJECT_KEYS.length;

/** Deterministic pseudo random numbers, so the page looks the same on every visit */
function createRandom(seed) {
	return () => {
		seed = (seed * 1664525 + 1013904223) % 4294967296;
		return seed / 4294967296;
	};
}

const random = createRandom(42);

function pick(values) {
	return values[Math.floor(random() * values.length)];
}

function clamp01(value) {
	return Math.min(1, Math.max(0, value));
}

function easeInOut(value) {
	return value < 0.5 ? 2 * value * value : 1 - (-2 * value + 2) ** 2 / 2;
}

function percentOfDay(hour) {
	return (hour - DAY_START) / (DAY_END - DAY_START) * 100;
}



/** A random week, with recordings that deviate from the plan like real ones do */
function generateWeek() {
	const planned = [];
	const actual = [];
	const focus = pick(PROJECT_KEYS);
	for(let day = 0; day < DAYS.length; day++) {
		let time = DAY_START + pick([0, 0.5, 1]);
		for(let block = 0; block < 3 && time < DAY_END - 1.5; block++) {
			const project = random() < 0.5 ? focus : pick(PROJECT_KEYS);
			const end = Math.min(time + pick([1, 1.5, 2, 2.5, 3]), DAY_END);
			planned.push([day, time, end, project]);
			time = end + pick([0, 0.5, 1]);
		}
	}
	planned.forEach(([day, start, end, project], index) => {
		if(random() < 0.08) {
			// Skipped
			return;
		}
		const next = planned[index + 1];
		const latest = next && next[0] === day ? next[1] : DAY_END;
		const actualStart = start + pick([0, 0.25, 0.5]);
		const actualEnd = Math.min(latest, Math.max(actualStart + 0.5, end + pick([-0.75, -0.25, 0.25, 0.5])));
		// Sometimes something else came up
		const actualProject = random() < 0.2 ? pick(PROJECT_KEYS) : project;
		actual.push([day, actualStart, actualEnd, actualProject]);
	});
	return { planned, actual };
}

/**
 * Hours that flowed from planned to tracked time in [week] until [day] at [hour], with the recordings ending at [ends].
 * Like the statistics of the app, each day is split at every start and end of a block: planned time that was tracked
 * flows from the planned to the tracked project, tracked time outside of the plan flows from "Unplanned time" and
 * planned time without recording to "Not tracked". Returns `flows[from][to]`, with [OTHER_NODE] for both of them.
 */
function weekFlows(week, ends, untilDay, untilHour) {
	const flows = Array.from({ length: OTHER_NODE + 1 }, () => new Array(OTHER_NODE + 1).fill(0));
	for(let day = 0; day <= untilDay; day++) {
		const cutoff = day < untilDay ? DAY_END : untilHour;
		const clip = (blocks, endOf) => blocks
			.map((block, index) => [block, Math.min(endOf(block, index), cutoff)])
			.filter(([[blockDay, start], end]) => blockDay === day && start < end)
			.map(([[, start, , project], end]) => [start, end, PROJECT_KEYS.indexOf(project)]);
		const planned = clip(week.planned, ([, , end]) => end);
		const actual = clip(week.actual, (_, index) => ends[index]);
		const boundaries = [...new Set([...planned, ...actual].flatMap(([start, end]) => [start, end]))].sort((a, b) => a - b);
		for(let i = 0; i + 1 < boundaries.length; i++) {
			const middle = (boundaries[i] + boundaries[i + 1]) / 2;
			const covering = (blocks) => blocks.find(([start, end]) => start <= middle && middle < end)?.[2] ?? OTHER_NODE;
			const from = covering(planned);
			const to = covering(actual);
			if(from !== OTHER_NODE || to !== OTHER_NODE) {
				flows[from][to] += boundaries[i + 1] - boundaries[i];
			}
		}
	}
	return flows;
}

/** Hours recorded per project in [week], with the recordings ending at [ends] */
function hoursPerProject(week, ends) {
	const hours = Object.fromEntries(PROJECT_KEYS.map((key) => [key, 0]));
	week.actual.forEach(([, start, , project], index) => {
		hours[project] += Math.max(0, ends[index] - start);
	});
	return hours;
}

/** Formats hours like the app (`HH:MM`) */
function formatHours(hours) {
	const minutes = Math.round(hours * 60);
	return `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`;
}

/** When each phase of [week] starts, in seconds since the start of the week */
function createTimeline(week) {
	let time = week.planned.length * TIMING.plannedStagger + TIMING.beforeRecording;
	const actual = week.actual.map(([, start, end]) => {
		const timing = { from: time, to: time + (end - start) * TIMING.secondsPerHour };
		time = timing.to;
		return timing;
	});
	const fadeOut = time + TIMING.hold;
	return { actual, actualEnd: time, fadeOut, end: fadeOut + TIMING.fadeOut + TIMING.afterFadeOut };
}

function setUpHero() {
	const hoursElement = document.getElementById("demo-hours");
	const daysElement = document.getElementById("demo-days");
	const titleElement = document.getElementById("demo-title");
	const projectsElement = document.getElementById("demo-projects");
	const flowElement = document.getElementById("plan-flow-chart");
	if(!hoursElement || !daysElement || !projectsElement || !flowElement) {
		return;
	}

	// The calendar is sized by the shown hours (see .demo-calendar)
	const calendar = daysElement.parentElement;
	calendar.style.setProperty("--hour-height", `${HOUR_HEIGHT}px`);
	calendar.style.setProperty("--day-hours", String(DAY_END - DAY_START));
	for(let hour = DAY_START; hour <= DAY_END; hour += HOUR_LABEL_STEP) {
		const label = document.createElement("span");
		label.textContent = `${hour}:00`;
		label.style.top = `${percentOfDay(hour)}%`;
		hoursElement.appendChild(label);
	}

	/** Tracked hours (before the current week) and tasks of every project, with the elements that show them */
	const projectStates = Object.fromEntries(Object.entries(PROJECTS).map(([key, { name, color, hours, tasks }]) => {
		const element = document.createElement("div");
		element.className = "demo-project";
		element.style.setProperty("--project-color", color);
		const nameElement = document.createElement("div");
		nameElement.className = "demo-project-name";
		nameElement.textContent = name;
		const progress = document.createElement("div");
		progress.className = "task-progress";
		const bar = document.createElement("div");
		bar.className = "progress-bar";
		const fill = document.createElement("div");
		fill.className = "task-progress-fill";
		const label = document.createElement("span");
		label.className = "task-progress-label";
		bar.appendChild(fill);
		progress.append(bar, label);
		element.append(nameElement, progress);
		projectsElement.appendChild(element);
		return [key, { hours, tasks: { ...tasks }, fill, label }];
	}));

	const columns = DAYS.map((day) => {
		const label = document.createElement("div");
		label.className = "demo-day-label";
		label.textContent = day;
		label.style.gridRow = "1";
		daysElement.appendChild(label);

		const column = document.createElement("div");
		column.className = "demo-day-column";
		column.style.gridRow = "2";
		daysElement.appendChild(column);
		return column;
	});

	// Like PlanFlowCard of the app: planned projects are paler than the tracked ones
	const muted = getComputedStyle(document.documentElement).getPropertyValue("--text-muted").trim() || "#888888";
	const projectNodes = PROJECT_KEYS.map((key) => PROJECTS[key]);
	const flowChart = createSankey(flowElement, {
		left: [
			...projectNodes.map(({ name, color }) => ({ label: name, color })),
			{ label: "Unplanned time", color: muted, opacity: 0.5 },
		],
		right: [...projectNodes.map(({ name, color }) => ({ label: name, color })), { label: "Not tracked", color: muted }],
		height: PLAN_FLOW.height,
		nodeGap: PLAN_FLOW.nodeGap,
		fadeValue: PLAN_FLOW.fadeHours,
		linkOpacity: 0.5,
	});
	const linkAt = (from, to) => flowChart.links[from * (OTHER_NODE + 1) + to];

	/** Flows of the previous weeks, which fade out a bit with every new week */
	let history = weekFlows({ planned: [], actual: [] }, [], 0, DAY_START);
	const addToHistory = (flows) => {
		history = history.map((row, from) => row.map((value, to) => (value + flows[from][to]) * PLAN_FLOW.decay));
	};
	const fullFlows = (week) => weekFlows(week, week.actual.map(([, , end]) => end), DAYS.length - 1, DAY_END);
	for(let i = 0; i < PLAN_FLOW.historyWeeks; i++) {
		addToHistory(fullFlows(generateWeek()));
	}

	let weekNumber = FIRST_WEEK_NUMBER;
	let week;
	let timeline;
	let plannedElements;
	let actualElements;

	/** When the task items of [week] get checked off: { time, element, project } */
	let taskChecks;

	function renderTaskProgress({ tasks, fill, label }) {
		fill.style.width = `${tasks.done / tasks.total * 100}%`;
		label.textContent = `${tasks.done} / ${tasks.total} tasks`;
	}

	/** Adds the task items to [bar] and plans when they are checked off (while the recording grows past them) */
	function addTasks(bar, [, start, end, project], { from, to }) {
		const list = document.createElement("div");
		list.className = "mini-tasks";
		const count = Math.min(MAX_TASKS_PER_RECORDING, Math.max(1, Math.floor((end - start) / HOURS_PER_TASK)));
		for(let index = 0; index < count; index++) {
			const task = document.createElement("div");
			task.className = "mini-task";
			const checkbox = document.createElement("span");
			checkbox.className = "mini-task-checkbox";
			const title = document.createElement("span");
			title.className = "mini-task-title";
			title.style.setProperty("--title-width", `${pick([40, 55, 70, 85])}%`);
			task.append(checkbox, title);
			list.appendChild(task);
			if(random() < TASK_DONE_CHANCE) {
				taskChecks.push({ time: from + (to - from) * (index + 1) / count, element: task, project });
			}
		}
		bar.appendChild(list);
	}

	function checkTask({ element, project }) {
		element.classList.add("done");
		const state = projectStates[project];
		state.tasks.done = Math.min(state.tasks.total, state.tasks.done + 1);
		renderTaskProgress(state);
	}

	function startWeek(nextWeek) {
		if(week) {
			const hours = hoursPerProject(week, week.actual.map(([, , end]) => end));
			for(const key of PROJECT_KEYS) {
				projectStates[key].hours += hours[key];
			}
			addToHistory(fullFlows(week));
		}
		week = nextWeek;
		timeline = createTimeline(week);
		titleElement.textContent = `Week ${weekNumber}`;
		columns.forEach((column) => column.replaceChildren());

		plannedElements = week.planned.map(([day, start, end, project]) => {
			const block = document.createElement("div");
			block.className = "demo-block demo-planned";
			block.title = PROJECTS[project].name;
			block.style.setProperty("--block-color", PROJECTS[project].color);
			block.style.top = `${percentOfDay(start)}%`;
			block.style.height = `${percentOfDay(end) - percentOfDay(start)}%`;
			columns[day].appendChild(block);
			return block;
		});
		for(const state of Object.values(projectStates)) {
			if(state.tasks.total - state.tasks.done < MIN_OPEN_TASKS) {
				state.tasks.total += TASKS_ADDED;
			}
			renderTaskProgress(state);
		}
		taskChecks = [];
		actualElements = week.actual.map((recording, index) => {
			const [day, start, , project] = recording;
			const bar = document.createElement("div");
			bar.className = "demo-block demo-actual";
			bar.style.setProperty("--block-color", PROJECTS[project].color);
			bar.style.top = `${percentOfDay(start)}%`;
			addTasks(bar, recording, timeline.actual[index]);
			columns[day].appendChild(bar);
			return bar;
		});
	}

	/** Sets the plan flow chart to the previous weeks plus [week] until the end of the newest grown recording */
	function updateFlow(time, grownEnds) {
		let current = -1;
		timeline.actual.forEach(({ from }, index) => {
			if(time >= from) {
				current = index;
			}
		});
		const [day, , , project] = week.actual[current] ?? [0];
		const flows = time >= timeline.actualEnd
			? fullFlows(week)
			: weekFlows(week, grownEnds, day, current < 0 ? DAY_START : grownEnds[current]);
		flowChart.links.forEach((link) => link.target = history[link.from][link.to] + flows[link.from][link.to]);

		// Highlights the link that the growing recording flows into
		let active = null;
		const { from, to } = timeline.actual[current] ?? {};
		if(current >= 0 && time < to && time > from) {
			const hour = grownEnds[current] - 0.01;
			const planned = week.planned.find(([plannedDay, start, end]) => plannedDay === day && start <= hour && hour < end);
			active = linkAt(planned ? PROJECT_KEYS.indexOf(planned[3]) : OTHER_NODE, PROJECT_KEYS.indexOf(project));
		}
		flowChart.links.forEach((link) => link.path.classList.toggle("active", link === active));
	}

	function render(time) {
		const fadeOut = clamp01((time - timeline.fadeOut) / TIMING.fadeOut);

		plannedElements.forEach((block, index) => {
			const fadeIn = clamp01((time - index * TIMING.plannedStagger) / TIMING.plannedFadeIn);
			block.style.opacity = String(fadeIn * (1 - fadeOut));
			block.style.transform = `scale(${0.94 + 0.06 * fadeIn})`;
		});

		const grownEnds = week.actual.map(([, start, end], index) => {
			const { from, to } = timeline.actual[index];
			const progress = clamp01((time - from) / (to - from));
			const grownEnd = start + (end - start) * progress;
			const bar = actualElements[index];
			bar.style.height = `${percentOfDay(grownEnd) - percentOfDay(start)}%`;
			bar.style.opacity = String(1 - fadeOut);
			bar.style.transform = `scale(${1 - 0.5 * easeInOut(fadeOut)})`;
			bar.classList.toggle("running", progress > 0 && progress < 1);
			return grownEnd;
		});

		updateFlow(time, grownEnds);
	}

	startWeek(FIRST_WEEK);

	if(reducedMotion) {
		taskChecks.forEach(checkTask);
		render(timeline.actualEnd);
		flowChart.links.forEach((link) => link.value = link.target);
		flowChart.render();
		window.addEventListener("resize", flowChart.render);
		return;
	}

	// The story only advances while the demo is on screen, so it does not start before anyone can see it
	let isDemoVisible = true;
	const demo = document.querySelector(".hero-demo");
	if(demo && "IntersectionObserver" in window) {
		new IntersectionObserver(([entry]) => {
			isDemoVisible = entry.isIntersecting;
		}, { threshold: 0.4 }).observe(demo);
	}

	let time = 0;
	let lastFrame = performance.now();
	function frame(now) {
		// Limits the step, so the animation does not jump after the tab was in the background
		const delta = Math.min(0.1, (now - lastFrame) / 1000);
		lastFrame = now;
		if(isDemoVisible) {
			const previous = time;
			time += delta;
			for(const check of taskChecks) {
				if(previous < check.time && time >= check.time) {
					checkTask(check);
				}
			}
			if(time >= timeline.end) {
				weekNumber = weekNumber % 52 + 1;
				startWeek(generateWeek());
				time = 0;
			}
			render(time);
			const step = 1 - Math.exp(-PLAN_FLOW.easing * delta);
			flowChart.links.forEach((link) => link.value += (link.target - link.value) * step);
			flowChart.render();
		}
		requestAnimationFrame(frame);
	}
	render(0);
	// Starts with the previous weeks, so the chart does not grow from nothing
	flowChart.links.forEach((link) => link.value = link.target);
	flowChart.render();
	requestAnimationFrame(frame);
}

// ---------- Your day at a glance: the timeline of the home screen ----------
//
// A time-lapse of one workday in the phone mockup, showing the recording tab of the home screen in its day view.
// Like in the app, the timeline follows the current time, which stays an hour below its top: timeblocks on the left,
// recordings on the right. The recording controls sit at the bottom: their button is "tapped" whenever a recording
// starts or stops. Twice a day the time stands still while the tasks button is "tapped" and tasks of the selected
// project are checked off in a full screen dialog.

const DAY_DEMO = {
	/** Time of day at which the time-lapse starts and ends */
	start: 8.5,
	end: 17.75,
	/** Hours drawn on the timeline (the whole day, like in the app) */
	firstHour: 0,
	lastHour: 24,
	/** One pixel per minute in the app, scaled down like the rest of the phone */
	hourHeight: 44,
	/** How long before the current time the timeline starts, like _nowDistanceFromTop of the home screen */
	nowDistanceFromTop: 1,
	/** Sizes of EventCardTile of the app, scaled down like the rest of the phone */
	minTileHeight: 17.5,
	cardMargin: 1,
	cardPaddingY: 1,
	lineHeight: 10.8,
	descriptionLineHeight: 9.6,
	/** Below these heights, cards only show their indicators or no duration (see _TileSize in the app) */
	tinyHeight: 11.7,
	compactHeight: 29,
	/** Height of the task button with its top margin, and the gap above it if there is room */
	buttonHeight: 38,
	buttonGap: 7,
	/** When the recording controls are dragged down and up again */
	expandAt: 16.5,
	secondsPerHour: 2.4,
	fadeOut: 0.6,
};

/** The planned day: [start, end, project, description, recurring] */
const DAY_TIMEBLOCKS = [
	[9, 11, "web", "Initial sketch"],
	[11, 11.5, "team", null, true],
	[12.5, 14, "writing", "Chapter 3"],
	[14, 15, "support", "Emails"],
	[15.5, 17.5, "web", "Navigation"],
];

/**
 * What really happened, with late starts, overruns and some unplanned work: [start, end, project, description, breaks].
 * Breaks are added once the recording is done
 */
const DAY_RECORDINGS = [
	[9.25, 11, "web", "Initial sketch", [[10, 10.25]]],
	[11, 11.7, "team", null],
	[12, 12.6, "support", "Phone call"],
	[13.4, 14, "writing", "Chapter 3"],
	[14.1, 14.8, "support", "Emails"],
	[15, 17.25, "web", "Navigation"],
];

/** Tasks of the projects whose tasks are opened (see DAY_DIALOGS): [title, priority] */
const DAY_TASKS = {
	web: [["Sketch the hero", "high"], ["Build the navigation", "medium"], ["Pick fonts", "none"],
		["Write the intro", "none"], ["Test on phones", "low"]],
	support: [["Sort emails", "none"], ["Answer emails", "high"], ["Update the FAQ", "none"],
		["Call back Mr. Miller", "medium"], ["Collect feedback", "none"]],
};

/** When the tasks of the current project are opened, and the indexes of the tasks that are checked off then */
const DAY_DIALOGS = [
	{ at: 10.75, checks: [0] },
	{ at: 14.6, checks: [0, 1] },
];

/** Seconds since the tap on the tasks button */
const DAY_DIALOG_TIMING = {
	tapDelay: 0.25,
	firstCheck: 0.9,
	checkInterval: 0.6,
	close: 2.4,
	end: 2.7,
};

/** Default payment of each project, which the recording controls show: [type, amount] */
const DAY_PAYMENTS = {
	web: ["none", null],
	team: ["none", null],
	writing: ["perTask", 150],
	support: ["hourly", 45],
};

/** Icon and label of every payment type, like PaymentFormField of the app */
const PAYMENT_TYPES = {
	none: { icon: "moneyOff", label: "No payment" },
	hourly: { icon: "schedule", label: "Hourly rate" },
	perTask: { icon: "taskAlt", label: "Payment per task" },
};

function setUpDayDemo() {
	const timeline = document.getElementById("day-timeline");
	const content = document.getElementById("day-content");
	const nowLine = document.getElementById("day-now");
	const nowBadge = document.getElementById("day-now-badge");
	const controls = document.getElementById("day-controls");
	const button = document.getElementById("day-button");
	const buttonIcon = document.getElementById("day-button-icon");
	const projectElement = document.getElementById("day-project");
	const descriptionField = document.getElementById("day-description-field");
	const descriptionElement = document.getElementById("day-description");
	const paymentType = document.getElementById("day-payment-type");
	const paymentField = document.getElementById("day-payment-field");
	const paymentLabel = document.getElementById("day-payment-label");
	const paymentElement = document.getElementById("day-payment");
	const durationElement = document.getElementById("day-duration");
	const tasksButton = document.getElementById("day-tasks-button");
	const dialog = document.getElementById("day-dialog");
	const tasksElement = document.getElementById("day-tasks");
	if(!timeline || !content || !controls) {
		return;
	}

	// The app bar and the header of the day view
	const setIcon = (id, name) => {
		const element = document.getElementById(id);
		if(element) {
			element.insertAdjacentHTML("afterbegin", icon(name));
		}
	};
	setIcon("day-menu-icon", "menu");
	setIcon("day-view-icon", "viewDay");
	setIcon("day-today-icon", "calendarToday");
	setIcon("day-page-previous", "arrowLeft");
	setIcon("day-page-next", "arrowRight");
	setIcon("day-tasks-button", "checklist");
	setIcon("day-dialog-close", "close");
	setIcon("day-dialog-project", "work");
	const today = new Date();
	document.getElementById("day-today-number").textContent = String(today.getDate());
	document.getElementById("day-date").textContent = today.toLocaleDateString("en-US",
		{ weekday: "short", month: "short", day: "numeric", year: "numeric" });

	const { firstHour, lastHour, hourHeight } = DAY_DEMO;
	const y = (hour) => (hour - firstHour) * hourHeight;
	content.style.height = `${y(lastHour)}px`;
	content.classList.add("day-fade");

	const add = (className, top, text) => {
		const element = document.createElement("div");
		element.className = className;
		element.style.top = `${top}px`;
		if(text) {
			element.textContent = text;
		}
		content.appendChild(element);
		return element;
	};

	// Hour lines of the calendar, and the spine and hour badges of the CenterTimeline of the app
	for(let hour = firstHour; hour <= lastHour; hour++) {
		add("day-hour-line", y(hour));
		if(hour < lastHour) {
			add("day-half-tick", y(hour + 0.5));
		}
	}
	add("day-spine", 0);
	for(let hour = firstHour; hour <= lastHour; hour++) {
		add("day-hour-badge", y(hour), formatHours(hour % 24));
	}
	
	const createCard = (className, [start, , project, description, recurring]) => {
		const card = add(`day-card ${className}`, y(start));
		card.classList.toggle("recurring", recurring === true);
		card.style.setProperty("--card-color", PROJECTS[project].color);
		card.innerHTML = `
			<div class="day-card-row">
				<span class="day-card-title"></span>
				<span class="day-card-indicator day-card-recurring">${icon("repeat")}</span>
				<span class="day-card-indicator day-card-running"></span>
			</div>
			<div class="day-card-description"></div>`;
		card.querySelector(".day-card-title").textContent = PROJECTS[project].name;
		card.querySelector(".day-card-description").textContent = description ?? "";
		return card;
	};

	/**
	 * Lays out [card] like EventCardTile of the app: the parts that fit into its height, with the time from [start] to
	 * [end] (without [breaks]) as its duration
	 */
	const layoutCard = (card, [start, , project, description], end, breaks) => {
		const { minTileHeight, cardMargin, cardPaddingY, lineHeight, descriptionLineHeight } = DAY_DEMO;
		const durationHeight = (end - start) * hourHeight;
		const height = Math.max(minTileHeight, durationHeight);
		card.style.height = `${height - 2 * cardMargin}px`;
		card.style.marginTop = `${cardMargin}px`;
		card.classList.toggle("exceeding", durationHeight < height - 0.5);
		card.style.setProperty("--duration-height", `${durationHeight - cardMargin}px`);

		const innerHeight = height - 2 * cardMargin - 2 * cardPaddingY;
		const tiny = height < DAY_DEMO.tinyHeight;
		const compact = !tiny && height < DAY_DEMO.compactHeight;
		card.classList.toggle("tiny", tiny);
		card.classList.toggle("compact", compact);

		// The first title line has priority, then the task button, then the description
		const showButton = !tiny && !compact && innerHeight >= lineHeight + DAY_DEMO.buttonHeight;
		const buttonSpace = innerHeight >= lineHeight + DAY_DEMO.buttonHeight + DAY_DEMO.buttonGap
			? DAY_DEMO.buttonHeight + DAY_DEMO.buttonGap
			: DAY_DEMO.buttonHeight;
		const textHeight = innerHeight - (showButton ? buttonSpace : 0);
		const showDescription = !tiny && description !== null && textHeight >= lineHeight + descriptionLineHeight;
		const titleLines = Math.max(1, Math.floor((textHeight - (showDescription ? descriptionLineHeight : 0)) / lineHeight));
		card.classList.toggle("with-button", showButton);
		card.classList.toggle("with-button-gap", showButton && buttonSpace > DAY_DEMO.buttonHeight);
		card.classList.toggle("with-description", showDescription);
		card.style.setProperty("--title-lines", String(titleLines));
		card.style.setProperty("--description-lines", String(Math.max(1,
			Math.floor((textHeight - lineHeight) / descriptionLineHeight))));

		// Breaks are bands within the part of the card that shows the duration
		const breakElements = card.querySelectorAll(".day-card-break");
		if(breakElements.length !== breaks.length) {
			breakElements.forEach((element) => element.remove());
			breaks.forEach(() => {
				const element = document.createElement("div");
				element.className = "day-card-break";
				card.prepend(element);
			});
		}
		card.querySelectorAll(".day-card-break").forEach((element, index) => {
			const [breakStart, breakEnd] = breaks[index];
			element.style.top = `${(breakStart - start) * hourHeight - cardMargin}px`;
			element.style.height = `${(breakEnd - breakStart) * hourHeight}px`;
		});
	};

	const plannedCards = DAY_TIMEBLOCKS.map((block) => createCard("day-card-plan", block));
	const recordingCards = DAY_RECORDINGS.map((recording) => createCard("day-card-recording", recording));

	document.getElementById("day-description-icon").innerHTML = icon("title");

	/** The tasks of the projects, which keep whether they are done */
	const taskElements = Object.fromEntries(Object.entries(DAY_TASKS).map(([project, tasks]) => [project, tasks.map(([title, priority]) => {
		const task = document.createElement("div");
		task.className = "day-task";
		task.dataset.priority = priority;
		task.innerHTML = `<span class="day-task-checkbox"></span><span class="day-task-title"></span>`;
		task.querySelector(".day-task-title").textContent = title;
		setTaskDone(task, false);
		return task;
	})]));

	/** Shows whether [task] is done */
	function setTaskDone(task, isDone) {
		task.classList.toggle("done", isDone);
		task.querySelector(".day-task-checkbox").innerHTML = icon(isDone ? "checkBox" : "checkBoxBlank");
	}

	/** Like TaskList of the app: done tasks after the open ones */
	const orderedTasks = (project) => [
		...taskElements[project].filter((task) => !task.classList.contains("done")),
		...taskElements[project].filter((task) => task.classList.contains("done")),
	];

	function setField(field, valueElement, value) {
		valueElement.textContent = value ?? "";
		field.classList.toggle("empty", !value);
	}

	let selectedProject = null;
	let wasRecording = null;

	function render(now) {
		// Like the home screen: an hour of the past stays visible above the current time, but not before the day starts
		const top = Math.max(firstHour, now - DAY_DEMO.nowDistanceFromTop);
		const nowY = y(now) - y(top);
		content.style.transform = `translateY(${-y(top)}px)`;
		nowLine.style.top = `${nowY}px`;
		nowBadge.textContent = formatHours(now);

		DAY_TIMEBLOCKS.forEach((block, index) => layoutCard(plannedCards[index], block, block[1], []));

		let running = null;
		DAY_RECORDINGS.forEach((recording, index) => {
			const [start, end, project, , breaks = []] = recording;
			const card = recordingCards[index];
			const visible = now > start;
			const isRunning = visible && now < end;
			card.style.display = visible ? "" : "none";
			card.classList.toggle("running", isRunning);
			if(visible) {
				layoutCard(card, recording, Math.min(now, end), isRunning ? [] : breaks);
			}
			if(isRunning) {
				running = { start, project, description: recording[3] };
			}
		});

		// Like the app: the project of the recording, otherwise the one of the current timeblock
		const activeBlock = DAY_TIMEBLOCKS.find(([start, end]) => start <= now && now < end);
		const project = running?.project ?? activeBlock?.[2] ?? selectedProject ?? DAY_TIMEBLOCKS[0][2];
		if(project !== selectedProject) {
			selectedProject = project;
			controls.style.setProperty("--project-color", PROJECTS[project].color);
			projectElement.textContent = PROJECTS[project].name;
			const [type, amount] = DAY_PAYMENTS[project];
			paymentType.innerHTML = icon(PAYMENT_TYPES[type].icon);
			paymentLabel.textContent = PAYMENT_TYPES[type].label;
			paymentField.classList.toggle("disabled", type === "none");
			setField(paymentField, paymentElement, amount === null ? null : String(amount));
		}

		// Like the app: the description of the recording, otherwise the one of the current timeblock
		setField(descriptionField, descriptionElement, running ? running.description : activeBlock?.[3]);

		const isRecording = running !== null;
		if(isRecording !== wasRecording) {
			if(wasRecording !== null) {
				replayClass(button, "tapped");
			}
			wasRecording = isRecording;
			buttonIcon.innerHTML = icon(isRecording ? "stop" : "play");
		}
		controls.classList.toggle("recording", isRecording);
		if(isRecording) {
			const seconds = Math.floor((now - running.start) * 3600);
			const pad = (value) => String(value).padStart(2, "0");
			durationElement.textContent =
				`${pad(Math.floor(seconds / 3600))}:${pad(Math.floor(seconds / 60) % 60)}:${pad(seconds % 60)}`;
		}
	}

	if(reducedMotion) {
		render(10.7);
		return;
	}

	// Only runs while the phone is on screen, so the day starts when it can be seen
	let isVisible = !("IntersectionObserver" in window);
	if(!isVisible) {
		new IntersectionObserver(([entry]) => {
			isVisible = entry.isIntersecting;
		}, { threshold: 0.3 }).observe(timeline);
	}

	const dayDuration = (DAY_DEMO.end - DAY_DEMO.start) * DAY_DEMO.secondsPerHour;
	let time = 0;
	let nextDialog = 0;
	/** The entry of DAY_DIALOGS that is shown, with its progress. The time of day stands still meanwhile */
	let openDialog = null;

	function updateDialog(delta) {
		const { tapDelay, firstCheck, checkInterval, close, end } = DAY_DIALOG_TIMING;
		if(openDialog.project === null) {
			openDialog.project = selectedProject;
			dialog.style.setProperty("--project-color", PROJECTS[selectedProject].color);
			tasksElement.replaceChildren(...orderedTasks(selectedProject));
			replayClass(tasksButton, "tapped");
		}
		openDialog.elapsed += delta;
		const { project, elapsed, checks } = openDialog;
		dialog.classList.toggle("open", elapsed >= tapDelay && elapsed < close);
		if(openDialog.checked < checks.length && elapsed >= firstCheck + openDialog.checked * checkInterval) {
			const task = taskElements[project][checks[openDialog.checked]];
			openDialog.checked++;
			setTaskDone(task, true);
			replayClass(task, "checked");
			// A checked off task moves to the end of the list after a moment
			setTimeout(() => moveWithFlip(tasksElement, orderedTasks(project), 400), 200);
		}
		if(elapsed >= end) {
			openDialog = null;
		}
	}

	let lastFrame = performance.now();
	function frame(now) {
		const delta = Math.min(0.1, (now - lastFrame) / 1000);
		lastFrame = now;
		if(isVisible && openDialog) {
			updateDialog(delta);
		} else if(isVisible) {
			time += delta;
			if(time >= dayDuration + DAY_DEMO.fadeOut) {
				// Next day
				time = 0;
				nextDialog = 0;
				for(const tasks of Object.values(taskElements)) {
					tasks.forEach((task) => setTaskDone(task, false));
				}
				selectedProject = null;
			}
			const dialogTime = (DAY_DIALOGS[nextDialog]?.at - DAY_DEMO.start) * DAY_DEMO.secondsPerHour;
			if(time >= dialogTime) {
				time = dialogTime;
				openDialog = { ...DAY_DIALOGS[nextDialog], project: null, elapsed: 0, checked: 0 };
				nextDialog++;
			}
			const fading = time > dayDuration;
			content.style.opacity = fading ? "0" : "1";
			render(DAY_DEMO.start + Math.min(time, dayDuration) / DAY_DEMO.secondsPerHour);
		}
		requestAnimationFrame(frame);
	}
	render(DAY_DEMO.start);
	requestAnimationFrame(frame);
}

// ---------- Shared helpers of the task and team demos ----------

/** Visibility of [element] and a wait() that only lets time pass while it is on screen */
function createVisibleWait(element, threshold) {
	let isVisible = !("IntersectionObserver" in window);
	let waiting = [];
	if(!isVisible) {
		new IntersectionObserver(([entry]) => {
			isVisible = entry.isIntersecting;
			if(isVisible) {
				waiting.forEach((resolve) => resolve());
				waiting = [];
			}
		}, { threshold }).observe(element);
	}
	const whenVisible = () => isVisible ? Promise.resolve() : new Promise((resolve) => waiting.push(resolve));
	return {
		isVisible: () => isVisible,
		wait: async (ms) => {
			await whenVisible();
			await new Promise((resolve) => setTimeout(resolve, ms));
			await whenVisible();
		},
	};
}

/**
 * Restarts the CSS animation of [className] on [element]. The class is removed when the animation ends, so it does not
 * play again when the element is moved in the DOM (which restarts its animations)
 */
function replayClass(element, className) {
	element.classList.remove(className);
	void element.offsetWidth;
	element.classList.add(className);
	element.addEventListener("animationend", () => element.classList.remove(className), { once: true });
}

/**
 * Puts the children of [container] into the order of [elements]. Elements that move slide from their old place to the
 * new one (FLIP). Only elements that are out of place are moved, as moving an element restarts its animations
 */
function moveWithFlip(container, elements, duration = 0) {
	const before = new Map([...container.children].map((element) => [element, element.getBoundingClientRect().top]));
	elements.forEach((element, index) => {
		if(container.children[index] !== element) {
			container.insertBefore(element, container.children[index] ?? null);
		}
	});
	if(duration > 0) {
		for(const [element, top] of before) {
			const offset = top - element.getBoundingClientRect().top;
			if(Math.abs(offset) > 0.5) {
				element.animate(
					[{ translate: `0 ${offset}px` }, { translate: "0 0" }],
					{ duration, easing: "cubic-bezier(0.3, 0.9, 0.3, 1)" },
				);
			}
		}
	}
}

/** Paths of the Material icons that the app uses */
const ICONS = {
	checkBox: "M19 3H5c-1.11 0-2 .9-2 2v14c0 1.1.89 2 2 2h14c1.11 0 2-.9 2-2V5c0-1.1-.89-2-2-2zm-9 14l-5-5 1.41-1.41L10 14.17l7.59-7.59L19 8l-9 9z",
	checkBoxBlank: "M19 5v14H5V5h14m0-2H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2z",
	delete: "M6 19c0 1.1.9 2 2 2h8c1.1 0 2-.9 2-2V7H6v12zM8 9h8v10H8V9zm7.5-5l-1-1h-5l-1 1H5v2h14V4z",
	bell: "M12 22c1.1 0 2-.9 2-2h-4c0 1.1.9 2 2 2zm6-6v-5c0-3.07-1.63-5.64-4.5-6.32V4c0-.83-.67-1.5-1.5-1.5s-1.5.67-1.5 1.5v.68C7.64 5.36 6 7.92 6 11v5l-2 2v1h16v-1l-2-2zm-2 1H8v-6c0-2.48 1.51-4.5 4-4.5s4 2.02 4 4.5v6z",
	drag: "M11 18c0 1.1-.9 2-2 2s-2-.9-2-2 .9-2 2-2 2 .9 2 2zm-2-8c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0-6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm6 4c1.1 0 2-.9 2-2s-.9-2-2-2-2 .9-2 2 .9 2 2 2zm0 2c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0 6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z",
	expand: "M16.59 8.59L12 13.17 7.41 8.59 6 10l6 6 6-6z",
	add: "M19 13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z",
	dropDown: "M7 10l5 5 5-5z",
	title: "M5 4v3h5.5v12h3V7H19V4z",
	play: "M8 5v14l11-7z",
	stop: "M6 6h12v12H6z",
	moneyOff: "M12.5 6.9c1.78 0 2.44.85 2.5 2.1h2.21c-.07-1.72-1.12-3.3-3.21-3.81V3h-3v2.16c-.53.12-1.03.3-1.48.54l1.47 1.47c.41-.17.91-.27 1.51-.27zM5.33 4.06L4.06 5.33 7.5 8.77c0 2.08 1.56 3.21 3.91 3.91l3.51 3.51c-.34.48-1.05.91-2.42.91-2.06 0-2.87-.92-2.98-2.1h-2.2c.12 2.19 1.76 3.42 3.68 3.83V21h3v-2.15c.96-.18 1.82-.55 2.45-1.12l2.22 2.22 1.27-1.27L5.33 4.06z",
	schedule: "M11.99 2C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8zm.5-13H11v6l5.25 3.15.75-1.23-4.5-2.67z",
	taskAlt: "M22 5.18L10.59 16.6l-4.24-4.24 1.41-1.41 2.83 2.83 10-10L22 5.18zm-2.21 5.04c.13.57.21 1.17.21 1.78 0 4.42-3.58 8-8 8s-8-3.58-8-8 3.58-8 8-8c1.58 0 3.04.46 4.28 1.25l1.44-1.44C16.1 2.67 14.13 2 12 2 6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10c0-1.19-.22-2.33-.6-3.39l-1.61 1.61z",
	close: "M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z",
	work: "M20 6h-4V4c0-1.11-.89-2-2-2h-4c-1.11 0-2 .89-2 2v2H4c-1.11 0-1.99.89-1.99 2L2 19c0 1.11.89 2 2 2h16c1.11 0 2-.89 2-2V8c0-1.11-.89-2-2-2zm-6 0h-4V4h4v2z",
	menu: "M3 18h18v-2H3v2zm0-5h18v-2H3v2zm0-7v2h18V6H3z",
	viewDay: "M2 21h19v-3H2v3zM20 8H3c-.55 0-1 .45-1 1v6c0 .55.45 1 1 1h17c.55 0 1-.45 1-1V9c0-.55-.45-1-1-1zm-1 6H4v-4h15v4zM2 3v3h19V3H2z",
	calendarToday: "M20 3h-1V1h-2v2H7V1H5v2H4c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm0 18H4V10h16v11zm0-13H4V5h16v3z",
	arrowLeft: "M14 7l-5 5 5 5V7z",
	arrowRight: "M10 17l5-5-5-5v10z",
	repeat: "M7 7h10v3l4-4-4-4v3H5v6h2V7zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2v4z",
	checklist: "M22 7h-9v2h9V7zm0 8h-9v2h9v-2zM5.54 11L2 7.46l1.41-1.41 2.12 2.12 4.24-4.24 1.41 1.41L5.54 11zm0 8L2 15.46l1.41-1.41 2.12 2.12 4.24-4.24 1.41 1.41L5.54 19z",
};

function icon(name, className = "") {
	return `<svg class="icon ${className}" viewBox="0 0 24 24" aria-hidden="true"><path d="${ICONS[name]}"/></svg>`;
}

// ---------- Tasks: the task list of a project ----------
//
// A short story that loops: every step starts on the next day (the date label advances), so the two tasks with a
// due date eventually become overdue. Meanwhile a task is dragged to the top of the untagged tasks, the top task is
// checked off and moves to the end, a task is added to the tag group and a reminder pops up for a task that is then
// checked off. Like in the app, untagged tasks come first, followed by every tag group, and done tasks come last.

/** [due] and [reminder] are days after the first day of the demo */
const DEMO_TASKS = [
	{ id: "a", title: "Fix the checkout bug", priority: "high", due: 2 },
	{ id: "b", title: "Update the screenshots", priority: "low", due: 3 },
	{ id: "c", title: "Reply to the beta feedback", priority: "low" },
	{ id: "d", title: "Pick a color palette", priority: "none", tag: "Design", reminder: 4 },
];
const ADDED_TASK = { id: "e", title: "Draw the new icons", priority: "medium", tag: "Design" };
const REMINDER_TIME = "09:00";

function setUpTasksDemo() {
	const rows = document.getElementById("task-rows");
	if(!rows) {
		return;
	}
	const dateLabel = document.getElementById("task-date");
	const progressFill = document.getElementById("task-progress-fill");
	const progressLabel = document.getElementById("task-progress-label");
	const notification = document.getElementById("task-notification");
	const notificationTitle = document.getElementById("task-notification-title");
	const { wait } = createVisibleWait(rows, 0.4);

	const firstDay = new Date();
	firstDay.setHours(0, 0, 0, 0);
	const dateOf = (offset) => new Date(firstDay.getFullYear(), firstDay.getMonth(), firstDay.getDate() + offset);
	const formatDate = (offset) =>
		dateOf(offset).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" });

	let day;
	let tasks;
	let elements;

	const tagHeader = document.createElement("div");
	tagHeader.className = "task-tag-header";
	const addButton = document.createElement("div");
	addButton.className = "task-add";
	addButton.innerHTML = `${icon("add")}<span>Add Task</span>`;

	function createRow(task) {
		const row = document.createElement("div");
		row.className = "task-row";
		row.dataset.priority = task.priority;
		row.innerHTML = `${icon("drag", "task-handle")}<div class="task-entry"><span class="task-checkbox"></span>`
			+ `<div class="task-body"><span class="task-title"></span></div>${icon("delete", "task-delete")}</div>`;
		row.querySelector(".task-title").textContent = task.title;
		return row;
	}

	/** Updates the contents of [row], like TaskEntryRow of the app */
	function renderRow(task, row) {
		row.classList.toggle("done", task.done);
		row.querySelector(".task-checkbox").innerHTML = icon(task.done ? "checkBox" : "checkBoxBlank");
		const body = row.querySelector(".task-body");
		const wasOverdue = body.querySelector(".task-line.overdue") !== null;
		body.querySelectorAll(".task-line").forEach((line) => line.remove());
		if(task.due !== undefined) {
			const isOverdue = !task.done && task.due < day;
			const line = document.createElement("span");
			line.className = "task-line";
			line.textContent = `${isOverdue ? "Was due" : "Due"} ${formatDate(task.due)}`;
			line.classList.toggle("overdue", isOverdue);
			body.append(line);
			if(isOverdue && !wasOverdue) {
				replayClass(line, "changed");
			}
		}
		if(task.reminder !== undefined && !task.done && task.reminder >= day) {
			const line = document.createElement("span");
			line.className = "task-line";
			line.innerHTML = `${icon("bell")}<span>${formatDate(task.reminder)} ${REMINDER_TIME}</span>`;
			body.append(line);
		}
	}

	/** Done tasks after the open ones, keeping the order of [tasks] otherwise */
	const doneLast = (list) => [...list.filter((task) => !task.done), ...list.filter((task) => task.done)];

	/** All elements of the list in the order the app shows them */
	function orderedElements() {
		const untagged = doneLast(tasks.filter((task) => !task.tag));
		const tagged = doneLast(tasks.filter((task) => task.tag));
		const done = tagged.filter((task) => task.done).length;
		tagHeader.innerHTML = `${icon("expand")}<span class="task-tag-name">Design</span>`
			+ `<span class="task-tag-count">${done} / ${tagged.length}</span>`;
		return [
			...untagged.map((task) => elements.get(task.id)),
			tagHeader,
			...tagged.map((task) => elements.get(task.id)),
			addButton,
		];
	}

	/** Renders the list. Elements that moved slide from their old place to the new one */
	function render(moveDuration = 0) {
		for(const task of tasks) {
			if(!elements.has(task.id)) {
				elements.set(task.id, createRow(task));
			}
			renderRow(task, elements.get(task.id));
		}
		moveWithFlip(rows, orderedElements(), moveDuration);
		const done = tasks.filter((task) => task.done).length;
		progressFill.style.width = `${done / tasks.length * 100}%`;
		progressLabel.textContent = `${done} / ${tasks.length} tasks`;
	}

	function setDay(newDay) {
		day = newDay;
		dateLabel.textContent = dateOf(day).toLocaleDateString("en-US", { weekday: "short", month: "short", day: "numeric" });
		replayClass(dateLabel, "changed");
		render();
	}

	function reset() {
		tasks = DEMO_TASKS.map((task) => ({ ...task, done: false }));
		elements = new Map();
		rows.replaceChildren();
		setDay(0);
	}

	async function check(id) {
		const task = tasks.find((task) => task.id === id);
		task.done = true;
		renderRow(task, elements.get(id));
		replayClass(elements.get(id), "checked");
		await wait(100);
		render(600);
	}

	// The demo keeps the height of the longest list, so the page does not move when the list grows or shrinks.
	// The window is at its top, so it grows into the reserved space
	function reserveHeight() {
		const demo = rows.closest(".tasks-demo");
		demo.style.minHeight = "";
		reset();
		tasks.push({ ...ADDED_TASK, done: false });
		render();
		demo.style.minHeight = `${demo.offsetHeight}px`;
		reset();
	}

	reserveHeight();
	if(reducedMotion) {
		window.addEventListener("resize", reserveHeight);
		return;
	}

	async function play() {
		for(;;) {
			await wait(1800);

			// A task is dragged to the top of the untagged tasks
			setDay(1);
			await wait(800);
			const dragged = elements.get("c");
			dragged.classList.add("dragging");
			await wait(450);
			tasks.unshift(...tasks.splice(tasks.findIndex((task) => task.id === "c"), 1));
			render(800);
			await wait(900);
			dragged.classList.remove("dragging");
			await wait(1000);

			// The top task is done and moves to the end
			setDay(2);
			await wait(800);
			await check(tasks.find((task) => !task.tag && !task.done).id);
			await wait(1400);

			// A task is added to the tag group
			setDay(3);
			await wait(800);
			replayClass(addButton, "tapped");
			await wait(400);
			tasks.push({ ...ADDED_TASK, done: false });
			render();
			const added = elements.get(ADDED_TASK.id);
			const height = added.offsetHeight;
			added.animate(
				[{ height: "0px", opacity: 0, overflow: "hidden" }, { height: `${height}px`, opacity: 1, overflow: "hidden" }],
				{ duration: 500, easing: "cubic-bezier(0.3, 0.9, 0.3, 1)" },
			);
			await wait(1600);

			// A reminder pops up, and its task is done
			setDay(4);
			await wait(900);
			const reminded = tasks.find((task) => task.reminder !== undefined);
			notificationTitle.textContent = reminded.title;
			notification.classList.add("visible");
			await wait(1500);
			await check(reminded.id);
			await wait(1200);
			notification.classList.remove("visible");
			await wait(2600);

			// The list shrinks back while it is hidden
			rows.classList.add("hidden");
			await wait(600);
			const fullHeight = rows.offsetHeight;
			reset();
			rows.animate(
				[{ height: `${fullHeight}px`, overflow: "hidden" }, { height: `${rows.offsetHeight}px`, overflow: "hidden" }],
				{ duration: 400, easing: "cubic-bezier(0.3, 0.9, 0.3, 1)" },
			);
			await wait(400);
			rows.classList.remove("hidden");
		}
	}
	play();
}

// ---------- Flow charts (like SankeyChart of the app) ----------

/**
 * A flow chart in [svg] from the [left] to the [right] nodes ({ label, color, opacity }), laid out like SankeyChart
 * of the app. Has a link from every left to every right node: set their `value` and call `render()`.
 * Nodes with less than [fadeValue] fade out and their gap shrinks, so they can appear and disappear smoothly.
 * With [formatValue], the value of a node is shown below its label if there is enough space.
 */
function createSankey(svg, {
	left: leftItems,
	right: rightItems,
	height,
	nodeWidth = 12,
	nodeGap = 10,
	labelGap = 6,
	maxLabelWidth = 150,
	fadeValue = 1,
	linkOpacity = 0.4,
	formatValue = null,
}) {
	const ns = "http://www.w3.org/2000/svg";
	const create = (name, attributes = {}, parent = svg) => {
		const element = document.createElementNS(ns, name);
		for(const [key, value] of Object.entries(attributes)) {
			element.setAttribute(key, value);
		}
		parent.append(element);
		return element;
	};

	const defs = create("defs");
	// Links first, so the nodes are drawn above them
	const links = [];
	leftItems.forEach((source, from) => rightItems.forEach((target, to) => {
		const id = `${svg.id}-gradient-${from}-${to}`;
		const gradient = create("linearGradient", { id }, defs);
		create("stop", { offset: "0", "stop-color": source.color, "stop-opacity": linkOpacity }, gradient);
		create("stop", { offset: "1", "stop-color": target.color, "stop-opacity": linkOpacity }, gradient);
		links.push({ from, to, value: 0, target: 0, path: create("path", { fill: `url(#${id})` }) });
	}));
	const createNode = (item, isLeft) => {
		const group = create("g");
		const node = {
			isLeft,
			rect: create("rect", { width: nodeWidth, rx: 2, fill: item.color, "fill-opacity": item.opacity ?? 1 }, group),
			label: create("text", { class: "flow-label", "text-anchor": isLeft ? "end" : "start" }, group),
			value: create("text", { class: "flow-value", "text-anchor": isLeft ? "end" : "start" }, group),
			group,
		};
		node.label.textContent = item.label;
		return node;
	};
	const left = leftItems.map((item) => createNode(item, true));
	const right = rightItems.map((item) => createNode(item, false));

	function placeColumn(nodes, x, scale, gaps) {
		const used = nodes.reduce((sum, node) => sum + node.total * scale, 0) + gaps;
		let y = Math.max(0, (height - used) / 2);
		for(const node of nodes) {
			node.x = x;
			node.y = y;
			node.height = node.total * scale;
			y += node.height + nodeGap * node.presence;
		}
	}

	function render() {
		const width = svg.clientWidth;
		svg.setAttribute("viewBox", `0 0 ${width} ${height}`);
		const labelWidth = Math.min(maxLabelWidth, width * 0.25);
		for(const node of [...left, ...right]) {
			node.total = 0;
		}
		for(const link of links) {
			left[link.from].total += link.value;
			right[link.to].total += link.value;
		}
		for(const node of [...left, ...right]) {
			node.presence = clamp01(node.total / fadeValue);
		}
		const gapsOf = (nodes) => Math.max(0, nodes.reduce((sum, node) => sum + node.presence, 0) - 1) * nodeGap;
		const leftGaps = gapsOf(left);
		const rightGaps = gapsOf(right);
		const total = left.reduce((sum, node) => sum + node.total, 0);
		const scale = Math.max(0, height - Math.max(leftGaps, rightGaps)) / Math.max(1, total);
		placeColumn(left, labelWidth, scale, leftGaps);
		placeColumn(right, width - labelWidth - nodeWidth, scale, rightGaps);

		// Links of a left node are stacked in the order of the right nodes and vice versa, which minimizes crossings
		const sourceOffsets = left.map((node) => node.y);
		const targetOffsets = right.map((node) => node.y);
		const x0 = labelWidth + nodeWidth;
		const x1 = width - labelWidth - nodeWidth;
		const xMid = (x0 + x1) / 2;
		const sourceTops = new Map();
		for(const link of [...links].sort((a, b) => a.to - b.to)) {
			sourceTops.set(link, sourceOffsets[link.from]);
			sourceOffsets[link.from] += link.value * scale;
		}
		for(const link of links) {
			const thickness = link.value * scale;
			const y0 = sourceTops.get(link);
			const y1 = targetOffsets[link.to];
			targetOffsets[link.to] += thickness;
			link.path.setAttribute("d", thickness < 0.05 ? "" : `M${x0},${y0} C${xMid},${y0} ${xMid},${y1} ${x1},${y1}`
				+ ` L${x1},${y1 + thickness} C${xMid},${y1 + thickness} ${xMid},${y0 + thickness} ${x0},${y0 + thickness} Z`);
		}

		for(const node of [...left, ...right]) {
			node.group.style.opacity = node.presence;
			node.rect.setAttribute("x", node.x);
			node.rect.setAttribute("y", node.y);
			node.rect.setAttribute("height", Math.max(node.presence > 0 ? 1 : 0, node.height));
			// The label and the value are only shown if they fit into the space of the node
			const space = node.height + nodeGap;
			const showValue = formatValue && space >= 28;
			const textX = node.isLeft ? node.x - labelGap : node.x + nodeWidth + labelGap;
			const center = node.y + node.height / 2;
			node.label.setAttribute("x", textX);
			node.label.setAttribute("y", center + (showValue ? -2 : 4));
			node.label.style.display = space >= 13 ? "" : "none";
			node.value.setAttribute("x", textX);
			node.value.setAttribute("y", center + 11);
			node.value.style.display = showValue ? "" : "none";
			if(showValue) {
				node.value.textContent = formatValue(node.total);
			}
		}
	}

	return { links, render };
}

// ---------- Teams: who works on what ----------
//
// The flow chart of the team statistics: the tracked time flows from every member (left) to the projects (right).
// Every few seconds, the next week is shown: the values change, and members join or are away. All values ease
// towards their new targets, so nodes and links grow, shrink, appear and disappear smoothly.

/** Colors like memberColor() of the app */
const FLOW_MEMBERS = [
	{ name: "Anna", color: "#4E79A7", focus: "web" },
	{ name: "Ben", color: "#F28E2B", focus: "support" },
	{ name: "Chris (you)", color: "#59A14F", focus: "writing" },
	{ name: "Dana", color: "#B07AA1", focus: "web" },
];
/** Indices of the members that tracked time in each week of the loop */
const FLOW_WEEKS = [[0, 1, 2], [0, 1, 2], [0, 1, 2, 3], [0, 1, 2, 3], [0, 2, 3], [0, 1, 2, 3], [0, 1, 3]];
const FLOW = {
	height: 240,
	/** Seconds that each week is shown */
	weekDuration: 3.4,
	/** How fast values move towards their targets (per second) */
	easing: 3.5,
	/** Hours below which a node fades out and its gap shrinks */
	fadeHours: 3,
};

function setUpTeamDemo() {
	const svg = document.getElementById("flow-chart");
	if(!svg) {
		return;
	}
	const periodLabel = document.getElementById("flow-period");
	const { isVisible } = createVisibleWait(svg, 0.3);
	const projects = PROJECT_KEYS.map((key) => PROJECTS[key]);
	const chart = createSankey(svg, {
		left: FLOW_MEMBERS.map(({ name, color }) => ({ label: name, color })),
		right: projects.map(({ name, color }) => ({ label: name, color })),
		height: FLOW.height,
		fadeValue: FLOW.fadeHours,
		formatValue: formatHours,
	});
	const { links, render } = chart;

	let week = 0;
	let weekNumber = FIRST_WEEK_NUMBER;
	const random = createRandom(7);

	/** New target hours for every link: each member works mostly on their focus project */
	function nextWeek() {
		const present = FLOW_WEEKS[week % FLOW_WEEKS.length];
		week++;
		weekNumber = weekNumber % 52 + 1;
		periodLabel.textContent = `Week ${weekNumber}`;
		replayClass(periodLabel, "changed");
		for(const link of links) {
			const member = FLOW_MEMBERS[link.from];
			const project = PROJECT_KEYS[link.to];
			if(!present.includes(link.from)) {
				link.target = 0;
			}
			else if(project === member.focus) {
				link.target = 12 + random() * 14;
			}
			else if(project === "team") {
				link.target = 2 + random() * 3;
			}
			else {
				link.target = random() < 0.45 ? 0 : 1 + random() * 7;
			}
		}
	}

	nextWeek();
	if(reducedMotion) {
		links.forEach((link) => link.value = link.target);
		render();
		window.addEventListener("resize", render);
		return;
	}

	let time = 0;
	let lastFrame = performance.now();
	function frame(now) {
		const delta = Math.min(0.1, (now - lastFrame) / 1000);
		lastFrame = now;
		if(isVisible()) {
			time += delta;
			if(time >= FLOW.weekDuration) {
				time = 0;
				nextWeek();
			}
			const step = 1 - Math.exp(-FLOW.easing * delta);
			for(const link of links) {
				link.value += (link.target - link.value) * step;
			}
			render();
		}
		requestAnimationFrame(frame);
	}
	render();
	requestAnimationFrame(frame);
}

// ---------- Download menus ----------
//
// Every platform card is a <details> element that opens its download links. Only one is open at a time (the shared
// name attribute does that in current browsers, this also covers older ones), and a click outside or Escape closes it.
// The legal menu of the footer behaves the same way.

function setUpPlatformMenus() {
	const menus = [...document.querySelectorAll(".platform-menu, .footer-menu")];
	for(const menu of menus) {
		menu.addEventListener("toggle", () => {
			if(!menu.open) {
				return;
			}
			for(const other of menus) {
				if(other !== menu) {
					other.open = false;
				}
			}
		});
	}
	document.addEventListener("click", event => {
		for(const menu of menus) {
			if(menu.open && !menu.contains(event.target)) {
				menu.open = false;
			}
		}
	});
	document.addEventListener("keydown", event => {
		if(event.key !== "Escape") {
			return;
		}
		for(const menu of menus) {
			if(menu.open) {
				menu.open = false;
				menu.querySelector("summary").focus();
			}
		}
	});
}

setUpPlatformMenus();
setUpHero();
setUpDayDemo();
setUpTasksDemo();
setUpTeamDemo();
