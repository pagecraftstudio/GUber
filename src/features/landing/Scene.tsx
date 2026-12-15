/** Dawn on a desert road, drawn in flat shapes. Decorative: the sun, two mountain ranges and a road running to the horizon. */
export function Scene({ className = '' }: { className?: string }) {
  return (
    <svg aria-hidden="true" viewBox="0 0 1600 700" preserveAspectRatio="xMidYMax slice" className={`absolute inset-0 size-full rtl:-scale-x-100 ${className}`}>
      <rect width="1600" height="700" className="fill-scene-sky" />
      <circle cx="1180" cy="400" r="120" className="fill-scene-sun" />
      <path d="M0 470 L180 380 L330 450 L520 340 L700 440 L880 390 L1060 460 L1250 370 L1430 440 L1600 400 V700 H0Z" className="fill-scene-far" />
      <path d="M0 540 L220 470 L420 530 L640 450 L860 520 L1080 470 L1300 530 L1600 480 V700 H0Z" className="fill-scene-mid" />
      <rect y="560" width="1600" height="140" className="fill-scene-near" />
      <path d="M700 560 H900 L1240 700 H360Z" className="fill-scene-road" />
      <path d="M798 566 H802 L812 700 H788Z" className="fill-scene-sky" opacity=".6" />
    </svg>
  );
}
