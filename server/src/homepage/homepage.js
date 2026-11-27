"use strict";

const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

/** [hours] were tracked and [tasks] were done before the first week of the demo */
const PROJECTS = {
	web: { name: "Website relaunch", color: "#E8742B", hours: 186.5, tasks: { done: 9, total: 24 } },
	team: { name: "Team meeting", color: "#3D7DD8", hours: 42.25, tasks: { done: 3, total: 6 } },
	writing: { name: "Writing", color: "#7B5EA7", hours: 97.75, tasks: { done: 6, total: 14 } },
	support: { name: "Support", color: "#2A9D8F", hours: 58.5, tasks: { done: 11, total: 15 } },
};

// ---------- Hero: plan vs. actual, landing in the heatmap ----------
//
// Every loop shows one week: the plan fades in, the recordings grow over it and the plan adherence counts up.
// Afterwards, every day collapses into a square (colored by its main project, shaded by its tracked hours)
// that flies into the newest column of the heatmap below. The heatmap then shifts by one week and the next
// week starts. While recordings grow, they reveal small task items, some of which get checked off. Below the plan
// adherence, every project shows its tracked hours and task progress, like the project list of the app.
// All of it runs on one clock that only advances while the demo is on screen.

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
	// What really happened: mostly on plan, but with late starts, overruns and some unplanned work
	actual: [
		[0, 0.25, 2.25, "web"], [0, 2.5, 3.75, "team"], [0, 4.25, 5.75, "writing"],
		[1, 0.5, 2.75, "web"], [1, 2.75, 3.5, "team"], [1, 4, 5.25, "support"],
		[2, 0.25, 1.5, "team"], [2, 2, 4.25, "web"], [2, 4.5, 6, "web"],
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
	collapse: 0.5,
	flight: 0.9,
	flightStagger: 0.12,
	beforeShift: 0.35,
	shift: 0.7,
};

/** Hours of a day that result in the darkest heatmap color */
const HOURS_FOR_FULL_LEVEL = DAY_END - DAY_START;
const HEATMAP_WEEKS = 70;
const HEATMAP_ROWS = 7;

/** Hours of a recording per task item that it shows */
const HOURS_PER_TASK = 0.66;
const MAX_TASKS_PER_RECORDING = 4;
/** Chance that a task item of a recording is checked off */
const TASK_DONE_CHANCE = 0.6;
/** New tasks are added to a project at the start of a week while fewer are open */
const MIN_OPEN_TASKS = 3;
const TASKS_ADDED = 5;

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
		const actualStart = start + pick([0, 0, 0.25, 0.5]);
		const actualEnd = Math.min(latest, Math.max(actualStart + 0.5, end + pick([-0.75, -0.25, 0, 0.25, 0.5])));
		// Sometimes something else came up
		const actualProject = random() < 0.12 ? pick(PROJECT_KEYS) : project;
		actual.push([day, actualStart, actualEnd, actualProject]);
	});
	return { planned, actual };
}

/** Same as the "Plan adherence" statistic of the app: planned time spent on the planned project */
function planAdherence(week, grownEnds) {
	let total = 0;
	let onPlan = 0;
	for(const [day, plannedStart, plannedEnd, project] of week.planned) {
		total += plannedEnd - plannedStart;
		week.actual.forEach(([actualDay, actualStart, , actualProject], index) => {
			if(actualDay === day && actualProject === project) {
				onPlan += Math.max(0, Math.min(plannedEnd, grownEnds[index]) - Math.max(plannedStart, actualStart));
			}
		});
	}
	return total ? onPlan / total : 0;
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

/** What a day looks like in the heatmap: the project with most tracked time and a level of 0-100 % */
function summarizeDays(week) {
	return DAYS.map((_, day) => {
		const hoursPerProject = {};
		let total = 0;
		for(const [actualDay, start, end, project] of week.actual) {
			if(actualDay === day) {
				hoursPerProject[project] = (hoursPerProject[project] ?? 0) + end - start;
				total += end - start;
			}
		}
		if(!total) {
			return null;
		}
		const project = Object.keys(hoursPerProject).reduce((a, b) => hoursPerProject[a] >= hoursPerProject[b] ? a : b);
		const level = Math.min(4, Math.max(1, Math.ceil(total / HOURS_FOR_FULL_LEVEL * 4)));
		return { color: PROJECTS[project].color, level: level * 25 };
	});
}

/** When each phase of [week] starts, in seconds since the start of the week */
function createTimeline(week) {
	let time = week.planned.length * TIMING.plannedStagger + TIMING.beforeRecording;
	const actual = week.actual.map(([, start, end]) => {
		const timing = { from: time, to: time + (end - start) * TIMING.secondsPerHour };
		time = timing.to;
		return timing;
	});
	const collapse = time + TIMING.hold;
	const flight = collapse + TIMING.collapse;
	const landings = DAYS.map((_, day) => flight + day * TIMING.flightStagger + TIMING.flight);
	const shift = landings[landings.length - 1] + TIMING.beforeShift;
	return { actual, actualEnd: time, collapse, flight, landings, shift, end: shift + TIMING.shift };
}

function setCellColor(cell, color, level) {
	cell.classList.remove("pending");
	if(level > 0) {
		cell.dataset.color = "";
		cell.style.setProperty("--cell-color", color);
		cell.style.setProperty("--level", `${level}%`);
	}
}

function createHeatmapCell(pending) {
	const cell = document.createElement("div");
	cell.className = pending ? "heatmap-cell pending" : "heatmap-cell";
	return cell;
}

/** Fills the heatmap with a year of random history and an empty (pending) column for the current week */
function setUpHeatmap(heatmap) {
	const fragment = document.createDocumentFragment();
	let focus = "web";
	for(let week = 0; week < HEATMAP_WEEKS - 1; week++) {
		if(random() < 0.3) {
			focus = pick(PROJECT_KEYS);
		}
		for(let weekday = 0; weekday < HEATMAP_ROWS; weekday++) {
			const cell = createHeatmapCell(false);
			const level = weekday >= 5 ? pick([0, 0, 0, 25]) : pick([0, 25, 50, 75, 100]);
			setCellColor(cell, PROJECTS[random() < 0.7 ? focus : pick(PROJECT_KEYS)].color, level);
			fragment.appendChild(cell);
		}
	}
	for(let weekday = 0; weekday < HEATMAP_ROWS; weekday++) {
		fragment.appendChild(createHeatmapCell(true));
	}
	heatmap.appendChild(fragment);
}

function setUpHero() {
	const hoursElement = document.getElementById("demo-hours");
	const daysElement = document.getElementById("demo-days");
	const titleElement = document.getElementById("demo-title");
	const projectsElement = document.getElementById("demo-projects");
	const adherenceValue = document.getElementById("adherence-value");
	const adherenceFill = document.getElementById("adherence-fill");
	const heatmap = document.getElementById("heatmap");
	if(!hoursElement || !daysElement || !heatmap || !projectsElement) {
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
		const stats = document.createElement("div");
		stats.className = "demo-project-stats";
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
		element.append(nameElement, stats, progress);
		projectsElement.appendChild(element);
		return [key, { hours, tasks: { ...tasks }, stats, fill, label }];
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

	const dots = DAYS.map(() => {
		const dot = document.createElement("div");
		dot.className = "flying-dot";
		document.body.appendChild(dot);
		return dot;
	});

	setUpHeatmap(heatmap);

	let weekNumber = FIRST_WEEK_NUMBER;
	let week;
	let timeline;
	let days;
	let plannedElements;
	let actualElements;
	/** The cells of the newest heatmap column, which the days of [week] fly into */
	let pendingCells;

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
		}
		week = nextWeek;
		timeline = createTimeline(week);
		days = summarizeDays(week);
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
		dots.forEach((dot, day) => {
			if(days[day]) {
				dot.style.setProperty("--cell-color", days[day].color);
			}
		});
		pendingCells = Array.from(heatmap.children).slice(-HEATMAP_ROWS);
	}

	function landDay(day) {
		const cell = pendingCells[day];
		setCellColor(cell, days[day]?.color, days[day]?.level ?? 0);
		cell.classList.add("landed");
		if(day === 0) {
			// Weekends are mostly free
			for(const weekend of pendingCells.slice(DAYS.length)) {
				setCellColor(weekend, days[0]?.color, pick([0, 0, 25]));
			}
		}
	}

	/** Lets a ripple run through the heatmap, starting at the newest week */
	function ripple() {
		const cells = heatmap.children;
		const weeks = cells.length / HEATMAP_ROWS;
		for(let index = 0; index < cells.length; index++) {
			const weeksAgo = weeks - 1 - Math.floor(index / HEATMAP_ROWS);
			cells[index].classList.remove("landed");
			cells[index].style.setProperty("--ripple-delay", `${weeksAgo * 0.025}s`);
		}
		heatmap.classList.remove("ripple");
		// Restarts the css animation
		void heatmap.offsetWidth;
		heatmap.classList.add("ripple");
	}

	/** Drops the oldest week of the heatmap and adds a new pending one */
	function finishShift() {
		for(let i = 0; i < HEATMAP_ROWS; i++) {
			heatmap.firstElementChild?.remove();
			heatmap.appendChild(createHeatmapCell(true));
		}
		heatmap.style.transform = "";
	}

	function center(rect) {
		return { x: rect.left + rect.width / 2, y: rect.top + rect.height / 2 };
	}

	function renderDots(time) {
		const cellRect = pendingCells[0].getBoundingClientRect();
		dots.forEach((dot, day) => {
			const flightStart = timeline.flight + day * TIMING.flightStagger;
			const visible = days[day] && time >= timeline.collapse && time < timeline.landings[day];
			dot.style.visibility = visible ? "visible" : "hidden";
			if(!visible) {
				return;
			}
			const from = center(columns[day].getBoundingClientRect());
			const to = center(pendingCells[day].getBoundingClientRect());
			const grow = clamp01((time - timeline.collapse) / TIMING.collapse);
			const progress = easeInOut(clamp01((time - flightStart) / TIMING.flight));
			// Flies in an arc, starting a bit larger than a heatmap cell
			const x = from.x + (to.x - from.x) * progress;
			const y = from.y + (to.y - from.y) * progress - Math.sin(Math.PI * progress) * 60;
			const scale = grow * (1.8 - 0.8 * progress);
			dot.style.width = `${cellRect.width}px`;
			dot.style.height = `${cellRect.height}px`;
			dot.style.transform =
				`translate(${x - cellRect.width / 2}px, ${y - cellRect.height / 2}px) scale(${scale})`;
		});
	}

	function render(time) {
		const collapse = clamp01((time - timeline.collapse) / TIMING.collapse);

		plannedElements.forEach((block, index) => {
			const fadeIn = clamp01((time - index * TIMING.plannedStagger) / TIMING.plannedFadeIn);
			block.style.opacity = String(fadeIn * (1 - collapse));
			block.style.transform = `scale(${0.94 + 0.06 * fadeIn})`;
		});

		const grownEnds = week.actual.map(([, start, end], index) => {
			const { from, to } = timeline.actual[index];
			const progress = clamp01((time - from) / (to - from));
			const grownEnd = start + (end - start) * progress;
			const bar = actualElements[index];
			bar.style.height = `${percentOfDay(grownEnd) - percentOfDay(start)}%`;
			bar.style.opacity = String(1 - collapse);
			bar.style.transform = `scale(${1 - 0.5 * collapse})`;
			bar.classList.toggle("running", progress > 0 && progress < 1);
			return grownEnd;
		});

		const weekHours = hoursPerProject(week, grownEnds);
		for(const key of PROJECT_KEYS) {
			const state = projectStates[key];
			state.stats.textContent =
				`${formatHours(weekHours[key])} h this week · ${formatHours(state.hours + weekHours[key])} h total`;
		}

		const adherence = planAdherence(week, grownEnds) * (1 - collapse);
		adherenceValue.textContent = String(Math.round(adherence * 100));
		adherenceFill.style.width = `${adherence * 100}%`;

		renderDots(time);

		const shift = easeInOut(clamp01((time - timeline.shift) / TIMING.shift));
		if(shift > 0) {
			const cells = heatmap.children;
			const columnWidth = cells[HEATMAP_ROWS].offsetLeft - cells[0].offsetLeft;
			heatmap.style.transform = `translateX(${-shift * columnWidth}px)`;
		} else {
			heatmap.style.transform = "";
		}
	}

	startWeek(FIRST_WEEK);

	if(reducedMotion) {
		taskChecks.forEach(checkTask);
		render(timeline.actualEnd);
		return;
	}

	// The story only advances while the demo is on screen, so it does not start before anyone can see it.
	// Once the days fly into the heatmap, it continues until the next week though: the flying squares are fixed
	// to the screen and would otherwise freeze in place when scrolling away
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
		if(isDemoVisible || time >= timeline.collapse) {
			const previous = time;
			time += delta;
			for(const check of taskChecks) {
				if(previous < check.time && time >= check.time) {
					checkTask(check);
				}
			}
			timeline.landings.forEach((landing, day) => {
				if(previous < landing && time >= landing) {
					landDay(day);
				}
			});
			if(previous < timeline.shift && time >= timeline.shift) {
				ripple();
			}
			if(time >= timeline.end) {
				finishShift();
				weekNumber = weekNumber % 52 + 1;
				startWeek(generateWeek());
				time = 0;
			}
			render(time);
		}
		requestAnimationFrame(frame);
	}
	render(0);
	requestAnimationFrame(frame);
}

// ---------- Your day at a glance: the timeline of the home screen ----------
//
// A time-lapse of one workday in the phone mockup. Like on the home screen of the app, the current time stays at
// the same height while the timeline scrolls past: timeblocks on the left, recordings on the right. The recording
// button is "tapped" whenever a recording starts or stops, and tasks of the selected project are checked off.

const DAY_DEMO = {
	/** Time of day at which the time-lapse starts and ends */
	start: 8.5,
	end: 17.75,
	/** Hours drawn on the timeline (the whole day, like in the app) */
	firstHour: 0,
	lastHour: 24,
	hourHeight: 56,
	/** Cards that are lower than this (in pixels) only show their title, like EventCardTile of the app */
	minDescriptionHeight: 26,
	secondsPerHour: 2.4,
	/** Position of the current time in the visible timeline, from the top */
	nowPosition: 0.25,
	fadeOut: 0.6,
};

/** The planned day: [start, end, project, description, recurring] */
const DAY_TIMEBLOCKS = [
	[9, 11, "web", "Homepage sketches"],
	[11, 11.5, "team", "Team meeting", true],
	[12.5, 14, "writing", "Chapter 3"],
	[14, 15, "support", "Emails"],
	[15.5, 17.5, "web", "Build the navigation"],
];

/** What really happened, with late starts, overruns and some unplanned work: [start, end, project, description] */
const DAY_RECORDINGS = [
	[9.25, 11, "web", "Homepage sketches"],
	[11, 11.7, "team", "Team meeting"],
	[12, 12.6, "support", "Phone call"],
	[13.4, 14, "writing", "Chapter 3"],
	[14.1, 14.8, "support", "Emails"],
	[15, 17.25, "web", "Build the navigation"],
];

/** Tasks of each project, with the time at which they are checked off (null if not today) */
const DAY_TASKS = {
	web: [["Sketch the hero", 10.2], ["Pick fonts", null], ["Build the navigation", 16.9]],
	team: [["Prepare the agenda", 11.3], ["Send the notes", null]],
	writing: [["Outline chapter 3", 13.8], ["Edit the intro", null]],
	support: [["Sort emails", 14.2], ["Answer emails", 14.6]],
};

function setUpDayDemo() {
	const body = document.getElementById("day-body");
	const content = document.getElementById("day-content");
	const nowLine = document.getElementById("day-now");
	const nowBadge = document.getElementById("day-now-badge");
	const controls = document.getElementById("day-controls");
	const button = document.getElementById("day-button");
	const projectElement = document.getElementById("day-project");
	const durationElement = document.getElementById("day-duration");
	const tasksElement = document.getElementById("day-tasks");
	const plannedElement = document.getElementById("day-planned");
	const trackedElement = document.getElementById("day-tracked");
	if(!body || !content || !controls) {
		return;
	}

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

	// Grid, spine and hour badges like the timeline of the app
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

	const setCardHeight = (card, height) => {
		card.style.height = `${height}px`;
		card.classList.toggle("compact", height < DAY_DEMO.minDescriptionHeight);
	};

	const createCard = (className, [start, end, project, description, recurring]) => {
		const card = add(`day-card ${className}`, y(start));
		card.style.setProperty("--card-color", PROJECTS[project].color);
		setCardHeight(card, (end - start) * hourHeight);
		const title = document.createElement("div");
		title.className = "day-card-title";
		title.textContent = `${recurring ? "↻ " : ""}${PROJECTS[project].name}`;
		const descriptionElement = document.createElement("div");
		descriptionElement.className = "day-card-description";
		descriptionElement.textContent = description;
		card.append(title, descriptionElement);
		return card;
	};
	DAY_TIMEBLOCKS.forEach((block) => createCard("day-card-plan", block));
	const recordingCards = DAY_RECORDINGS.map((recording) => createCard("day-card-recording", recording));

	const plannedHours = DAY_TIMEBLOCKS.reduce((sum, [start, end]) => sum + end - start, 0);
	plannedElement.textContent = `${formatHours(plannedHours)} h`;

	/** The task lists of the projects, so checking off a task is shown when the project is selected again */
	const taskElements = Object.fromEntries(Object.entries(DAY_TASKS).map(([project, tasks]) => [project, tasks.map(([title]) => {
		const task = document.createElement("li");
		task.className = "day-task";
		const checkbox = document.createElement("span");
		checkbox.className = "day-task-checkbox";
		checkbox.textContent = "✓";
		const titleElement = document.createElement("span");
		titleElement.className = "day-task-title";
		titleElement.textContent = title;
		task.append(checkbox, titleElement);
		return task;
	})]));

	let selectedProject = null;
	let wasRecording = false;

	function tap() {
		button.classList.remove("tapped");
		void button.offsetWidth;
		button.classList.add("tapped");
	}

	function render(now) {
		const nowY = body.clientHeight * DAY_DEMO.nowPosition;
		content.style.transform = `translateY(${nowY - y(now)}px)`;
		nowLine.style.top = `${nowY}px`;
		controls.style.top = `${nowY + hourHeight * 0.5}px`;
		nowBadge.textContent = formatHours(now);

		let tracked = 0;
		let running = null;
		DAY_RECORDINGS.forEach(([start, end, project], index) => {
			const card = recordingCards[index];
			const visible = now > start;
			const grownEnd = Math.min(now, end);
			card.style.display = visible ? "" : "none";
			setCardHeight(card, Math.max(0, grownEnd - start) * hourHeight);
			card.classList.toggle("running", visible && now < end);
			if(visible) {
				tracked += grownEnd - start;
				if(now < end) {
					running = { start, project };
				}
			}
		});
		trackedElement.textContent = `${formatHours(tracked)} h`;

		// Like the app: the project of the recording, otherwise the one of the current timeblock
		const activeBlock = DAY_TIMEBLOCKS.find(([start, end]) => start <= now && now < end);
		const project = running?.project ?? activeBlock?.[2] ?? selectedProject ?? DAY_TIMEBLOCKS[0][2];
		if(project !== selectedProject) {
			selectedProject = project;
			controls.style.setProperty("--project-color", PROJECTS[project].color);
			projectElement.textContent = PROJECTS[project].name;
			tasksElement.replaceChildren(...taskElements[project]);
		}
		DAY_TASKS[project].forEach(([, checkedAt], index) => {
			taskElements[project][index].classList.toggle("done", checkedAt !== null && now >= checkedAt);
		});

		const isRecording = running !== null;
		if(isRecording !== wasRecording) {
			wasRecording = isRecording;
			tap();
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
		}, { threshold: 0.3 }).observe(body);
	}

	const dayDuration = (DAY_DEMO.end - DAY_DEMO.start) * DAY_DEMO.secondsPerHour;
	let time = 0;
	let lastFrame = performance.now();
	function frame(now) {
		const delta = Math.min(0.1, (now - lastFrame) / 1000);
		lastFrame = now;
		if(isVisible) {
			time += delta;
			if(time >= dayDuration + DAY_DEMO.fadeOut) {
				// Next day
				time = 0;
				for(const tasks of Object.values(taskElements)) {
					tasks.forEach((task) => task.classList.remove("done"));
				}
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

setUpHero();
setUpDayDemo();
