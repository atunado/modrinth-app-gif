<script setup lang="ts">
import { Avatar } from '@modrinth/ui'
import { computed } from 'vue'

import {
	ACTIVE_INSTANCE_GIF_SLOT,
	createGifSlotId,
	useCanAnimateGifIcons,
	useGifAnimationSync,
	useGifIconSettings,
	withGifSlot,
} from '@/composables/use-gif-icon-settings'
import { useImageThumbnail } from '@/composables/use-image-thumbnail'
import { getInstanceIconUrl } from '@/helpers/instance'

const props = withDefaults(
	defineProps<{
		iconPath?: string | null
		instanceId: string
		modified?: string | number | null
		selected?: boolean
		hovered?: boolean
		installing?: boolean
	}>(),
	{
		iconPath: null,
		modified: null,
		selected: false,
		hovered: false,
		installing: false,
	},
)

const gifSettings = useGifIconSettings()
const canAnimateGifIcons = useCanAnimateGifIcons()
const gifSlotId = createGifSlotId()

const localGifIcon = computed(() => {
	const path = props.iconPath
	return path && !/^https?:/.test(path) && path.toLowerCase().endsWith('.gif') ? path : undefined
})

const needsStaticFrame = computed(
	() =>
		!!localGifIcon.value &&
		(!gifSettings.enableAnimatedGifIcons ||
			gifSettings.pauseWhenUnfocused ||
			gifSettings.sidebarAnimateOnlySelected),
)

const staticGifPath = computed(() => (needsStaticFrame.value ? localGifIcon.value : undefined))

const staticGifThumbnail = useImageThumbnail(
	staticGifPath,
	96,
	() => (props.modified != null ? String(props.modified) : ''),
	true,
)

const shouldAnimate = computed(() => {
	if (!gifSettings.enableAnimatedGifIcons) return false
	if (
		props.hovered &&
		(!gifSettings.sidebarAnimateOnlySelected || gifSettings.sidebarAnimateOnHover)
	) {
		return true
	}
	return canAnimateGifIcons.value && (!gifSettings.sidebarAnimateOnlySelected || props.selected)
})

const iconSrc = computed(() => {
	if (localGifIcon.value) {
		const animatedUrl = withGifSlot(
			getInstanceIconUrl(props.iconPath),
			props.selected ? ACTIVE_INSTANCE_GIF_SLOT : gifSlotId,
			localGifIcon.value,
		)
		return shouldAnimate.value ? animatedUrl : (staticGifThumbnail.value ?? animatedUrl)
	}
	return getInstanceIconUrl(props.iconPath)
})

useGifAnimationSync(
	() => localGifIcon.value,
	() => shouldAnimate.value,
	() => (props.selected ? ACTIVE_INSTANCE_GIF_SLOT : gifSlotId),
)
</script>

<template>
	<Avatar
		:src="iconSrc"
		size="28px"
		:tint-by="instanceId"
		:class="`transition-all ${installing ? 'brightness-[0.25] scale-[0.85]' : 'group-hover:brightness-75'}`"
		pad-transparent-corners
	/>
</template>
