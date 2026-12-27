<script setup lang="ts">
import { Avatar, truncatedTooltip } from '@modrinth/ui'
import { computed, ref } from 'vue'

import { useAppSettings } from '@/composables/use-app-settings.ts'
import {
	createGifSlotId,
	useCanAnimateGifIcons,
	useGifAnimationSync,
	useGifIconSettings,
	withGifSlot,
} from '@/composables/use-gif-icon-settings'
import { useImageThumbnail } from '@/composables/use-image-thumbnail'
import type { LibraryInstance } from '@/features/library/library-instance'
import { getInstanceIconUrl } from '@/helpers/instance'

const props = withDefaults(
	defineProps<{
		instance: LibraryInstance
		selected?: boolean
		dimmed?: boolean
	}>(),
	{
		selected: false,
		dimmed: false,
	},
)

const gifSettings = useGifIconSettings()
const canAnimateGifIcons = useCanAnimateGifIcons()
const gifSlotId = createGifSlotId()
const isHovered = ref(false)
const localGifIcon = computed(() => {
	const path = props.instance.icon_path
	return path && !/^https?:/.test(path) && path.toLowerCase().endsWith('.gif') ? path : undefined
})
const localIcon = computed(() => {
	const path = props.instance.icon_path
	const lower = path?.toLowerCase()
	return path && !/^https?:/.test(path) && !lower?.endsWith('.svg') && !lower?.endsWith('.gif')
		? path
		: undefined
})
const appSettings = useAppSettings()
const compactMode = computed(() => appSettings.compactInstanceCards)
const thumbnail = useImageThumbnail(
	localIcon,
	() => (compactMode.value ? 96 : 384),
	() => ('modified' in props.instance ? String(props.instance.modified) : ''),
)
const staticGifPath = computed(() =>
	localGifIcon.value &&
	(!gifSettings.enableAnimatedGifIcons ||
		gifSettings.pauseWhenUnfocused ||
		gifSettings.libraryAnimateOnlyOnHover)
		? localGifIcon.value
		: undefined,
)
const staticGifThumbnail = useImageThumbnail(
	staticGifPath,
	() => (compactMode.value ? 96 : 384),
	() => ('modified' in props.instance ? String(props.instance.modified) : ''),
	true,
)
const shouldAnimateGif = computed(
	() =>
		gifSettings.enableAnimatedGifIcons &&
		(isHovered.value || (canAnimateGifIcons.value && !gifSettings.libraryAnimateOnlyOnHover)),
)
const iconSrc = computed(() => {
	if (localGifIcon.value) {
		const animatedUrl = withGifSlot(
			getInstanceIconUrl(props.instance.icon_path),
			gifSlotId,
			localGifIcon.value,
		)
		return shouldAnimateGif.value ? animatedUrl : (staticGifThumbnail.value ?? animatedUrl)
	}
	return localIcon.value ? thumbnail.value : getInstanceIconUrl(props.instance.icon_path)
})

useGifAnimationSync(
	() => localGifIcon.value,
	() => shouldAnimateGif.value,
	() => gifSlotId,
)

const nameRef = ref<HTMLElement | null>(null)
const versionRef = ref<HTMLElement | null>(null)
</script>

<template>
	<div
		class="card-surface relative flex w-full min-w-0 select-none overflow-clip text-left transition-[background-color,border-color,filter]"
		@mouseenter="isHovered = true"
		@mouseleave="isHovered = false"
		:class="{
			'flex-row items-center justify-start gap-2.5 rounded-xl p-2.5': compactMode,
			'flex-col items-start justify-end gap-3 rounded-[20px] p-3': !compactMode,
			'[border-color:color-mix(in_srgb,var(--color-text-primary)_40%,transparent)] brightness-110':
				selected,
		}"
	>
		<div
			class="relative flex shrink-0 items-center max-w-full overflow-clip"
			:class="[
				compactMode ? 'size-10 rounded-lg' : 'aspect-square min-w-full rounded-2xl',
				{ 'bg-surface-1': dimmed },
			]"
		>
			<Avatar
				class="pointer-events-none outline-none"
				:class="[compactMode ? '!rounded-lg' : '!rounded-2xl', { 'opacity-25': dimmed }]"
				size="100%"
				:src="iconSrc"
				cache-icon
				:loading="localGifIcon ? 'eager' : 'lazy'"
				:tint-by="instance.id"
				alt=""
				no-shadow
				pad-transparent-corners
			/>
			<slot name="icon-overlay" :compact="compactMode" />
			<slot name="loading" :compact="compactMode" />
			<div
				class="absolute z-[1] flex items-center justify-center"
				:class="compactMode ? 'inset-0' : 'bottom-1.5 right-1.5 size-12'"
			>
				<slot name="leading" :compact="compactMode" />
			</div>
		</div>
		<div
			class="flex min-w-0 w-full flex-col items-start justify-center gap-1 px-0.5"
			:class="{ 'pr-10': compactMode }"
		>
			<p
				ref="nameRef"
				v-tooltip="truncatedTooltip(nameRef, instance.name)"
				class="m-0 w-full truncate text-base font-semibold leading-5 text-contrast"
			>
				{{ instance.name }}
			</p>
			<p
				ref="versionRef"
				v-tooltip="truncatedTooltip(versionRef, `${instance.loader} ${instance.game_version}`)"
				class="m-0 w-full truncate text-sm font-medium capitalize leading-[18px] text-primary"
			>
				{{ instance.loader }} {{ instance.game_version }}
			</p>
		</div>
		<slot name="overlay" :compact="compactMode" />
	</div>
</template>
