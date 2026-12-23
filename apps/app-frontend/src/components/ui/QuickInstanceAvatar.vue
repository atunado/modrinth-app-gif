<script setup lang="ts">
import { Avatar } from '@modrinth/ui'
import { computed } from 'vue'

import { useGifIconSettings } from '@/composables/use-gif-icon-settings'
import { useImageThumbnail } from '@/composables/use-image-thumbnail'
import { getInstanceIconUrl } from '@/helpers/instance'

const props = withDefaults(
	defineProps<{
		iconPath?: string | null
		instanceId: string
		modified?: string | number | null
		selected?: boolean
		installing?: boolean
	}>(),
	{
		iconPath: null,
		modified: null,
		selected: false,
		installing: false,
	},
)

const gifSettings = useGifIconSettings()

const localGifIcon = computed(() => {
	const path = props.iconPath
	return path && !/^https?:/.test(path) && path.toLowerCase().endsWith('.gif') ? path : undefined
})

const staticGifPath = computed(() =>
	localGifIcon.value && gifSettings.sidebarAnimateOnlySelected ? localGifIcon.value : undefined,
)

const staticGifThumbnail = useImageThumbnail(
	staticGifPath,
	96,
	() => (props.modified != null ? String(props.modified) : ''),
	true,
)

const iconSrc = computed(() => {
	if (localGifIcon.value && gifSettings.sidebarAnimateOnlySelected && !props.selected) {
		return staticGifThumbnail.value ?? getInstanceIconUrl(props.iconPath)
	}
	return getInstanceIconUrl(props.iconPath)
})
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
