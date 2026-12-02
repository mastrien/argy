import { mergeClassNames } from "@/lib/mergeClassNames";

export interface ArgyLogoProps {
  className?: string;
  decorative?: boolean;
  label?: string;
}

/** Vetor circular oficial da marca Argy (silhueta rosa sobre disco escuro). */
export function ArgyLogo({
  className,
  decorative = false,
  label = "Logo do Argy",
}: ArgyLogoProps) {
  const accessibilityProps = decorative
    ? { "aria-hidden": true as const }
    : { "aria-label": label, role: "img" as const };

  return (
    <svg
      {...accessibilityProps}
      className={mergeClassNames("size-9 shrink-0", className)}
      fill="none"
      viewBox="0 0 7.900293 7.9008097"
      xmlns="http://www.w3.org/2000/svg"
    >
      <g transform="translate(-2.1218343,-2.3218222)">
        <path
          d="M 6.0719808,2.3218221 A 3.9503675,3.9503675 0 0 0 2.1218343,6.2719686 3.9503675,3.9503675 0 0 0 3.4101278,9.1911702 V 4.7413127 l 1.1234456,-1.539441 1.2867432,1.539441 V 6.1004028 L 6.3510335,5.3733154 7.4553589,6.6951986 V 7.7809204 L 7.8796224,7.2000773 8.7415853,8.2315389 V 9.1839355 A 3.9503675,3.9503675 0 0 0 10.022127,6.2719686 3.9503675,3.9503675 0 0 0 6.0719808,2.3218221 Z"
          fill="#0d0d0d"
        />
        <path
          d="M 8.7415853,9.1839355 V 8.2315389 L 7.8796224,7.2000773 7.4553589,7.7809204 V 6.6951986 L 6.3510335,5.3733154 5.8203166,6.1004028 V 4.7413127 L 4.5335734,3.2018717 3.4101278,4.7413127 v 4.4498575 a 3.9503675,3.9503675 0 0 0 2.661853,1.0314618 3.9503675,3.9503675 0 0 0 2.6696045,-1.0386965 z"
          fill="#f75aa7"
        />
      </g>
    </svg>
  );
}
