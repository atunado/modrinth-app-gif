export interface SliderInsets {
	left: number
	top: number
	right: number
	bottom: number
}

export function measureSliderInsets(container: HTMLElement, target: HTMLElement): SliderInsets {
	let left = 0
	let top = 0
	let element: HTMLElement | null = target
	while (element && element !== container) {
		left += element.offsetLeft
		top += element.offsetTop
		const parent = element.offsetParent as HTMLElement | null
		if (parent && parent !== container) {
			left += parent.clientLeft
			top += parent.clientTop
		}
		element = parent
	}

	const innerWidth = container.clientWidth
	const innerHeight = container.clientHeight

	return {
		left,
		top,
		right: innerWidth - left - target.offsetWidth,
		bottom: innerHeight - top - target.offsetHeight,
	}
}
