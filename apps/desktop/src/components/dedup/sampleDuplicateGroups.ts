import { buildPickerSampleTrack } from "@/components/library/pickerSampleTracks";
import { type AudioDuplicateGroup, groupDuplicateAudio } from "@/domain/audioDuplicates";

/** Grupo fictício para stories. */
export function buildSampleDuplicateGroups(): AudioDuplicateGroup[] {
  return groupDuplicateAudio([
    {
      item: buildPickerSampleTrack("m1", "Ambient Wave"),
      sourceKey: "youtube:ambient123",
      sizeBytes: 7_340_032,
    },
    {
      item: buildPickerSampleTrack("m2", "Ambient Wave (cópia)"),
      sourceKey: "youtube:ambient123",
      sizeBytes: 7_340_032,
    },
  ]);
}
