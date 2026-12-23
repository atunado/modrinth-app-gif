import { convertFileSrc, invoke } from '@tauri-apps/api/core'
import { type MaybeRefOrGetter, ref, toValue, watch } from 'vue'

let queue: Promise<void> = Promise.resolve()
const thumbnailCache = new Map<string, string>()

export function useImageThumbnail(
	path: MaybeRefOrGetter<string | null | undefined>,
	size: MaybeRefOrGetter<number>,
	revision: MaybeRefOrGetter<string | number | undefined> = undefined,
	staticFrame: MaybeRefOrGetter<boolean> = false,
) {
	const thumbnail = ref<string>()
	watch(
		[
			() => toValue(path),
			() => toValue(size),
			() => toValue(revision),
			() => toValue(staticFrame),
		],
		([source, pixels, rev, isStatic], [previousSource, previousPixels, , previousStatic], onCleanup) => {
			if (!source) {
				thumbnail.value = undefined
				return
			}
			const cacheKey = `${source}|${pixels}|${rev ?? ''}|${isStatic ? '1' : '0'}`
			const cached = thumbnailCache.get(cacheKey)
			if (cached) {
				thumbnail.value = cached
				return
			}
			if (
				source !== previousSource ||
				pixels !== previousPixels ||
				isStatic !== previousStatic
			) {
				thumbnail.value = undefined
			}
			let active = true
			onCleanup(() => {
				active = false
			})
			queue = queue.then(async () => {
				if (!active) return
				const cachedLater = thumbnailCache.get(cacheKey)
				if (cachedLater) {
					thumbnail.value = cachedLater
					return
				}
				try {
					const url = await invoke<string>('plugin:utils|get_image_thumbnail', {
						path: source,
						size: pixels,
						staticFrame: isStatic,
					})
					thumbnailCache.set(cacheKey, url)
					if (active) thumbnail.value = url
				} catch (error) {
					console.warn('Could not create image thumbnail', error)
					if (active) thumbnail.value = convertFileSrc(source)
				}
			})
		},
		{ immediate: true },
	)
	return thumbnail
}
