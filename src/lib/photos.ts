import type { Member, Photo } from './streaks.ts'

const HOUR = 3_600_000

/** Photos are only for today's effort: partners can see one for this long, then it's gone. */
export const PHOTO_HOURS = 24

/** This person's photo, while partners can still see it. */
export function freshPhoto(member: Member, now: Date): Photo | undefined {
  const age = member.photo ? now.getTime() - Date.parse(member.photo.at) : -1
  return age >= 0 && age < PHOTO_HOURS * HOUR ? member.photo : undefined
}

export function photoAge(photo: Photo, now: Date): string {
  const hours = Math.floor((now.getTime() - Date.parse(photo.at)) / HOUR)
  return hours < 1 ? 'Just now' : `${hours}h ago`
}

/**
 * Crops a picture to a small square JPEG in the browser.
 * Redrawing it also drops the hidden details phones add, such as where it was taken.
 */
export async function squarePhoto(file: Blob, size = 720): Promise<string> {
  const image = await createImageBitmap(file)
  const side = Math.min(image.width, image.height)
  const canvas = document.createElement('canvas')
  canvas.width = canvas.height = Math.min(size, side)
  canvas.getContext('2d')!.drawImage(image, (image.width - side) / 2, (image.height - side) / 2, side, side, 0, 0, canvas.width, canvas.height)
  image.close()
  return canvas.toDataURL('image/jpeg', .82)
}
