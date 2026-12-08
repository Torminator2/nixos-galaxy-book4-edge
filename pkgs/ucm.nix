# alsa-ucm-conf plus the port's Book4 Edge profile. Without a profile the sound card
# has no usable devices. ALSA picks conf.d/<driver>/<card long name>.conf, and the long
# name carries the SKU suffix, so set cardLongName to what /proc/asound/cards shows.
{
  lib,
  runCommand,
  alsa-ucm-conf,
  book4,
  cardLongName ? null,
}:
runCommand "alsa-ucm-conf-book4-edge" { } ''
  cp -r --no-preserve=mode ${alsa-ucm-conf} $out
  d=$out/share/alsa/ucm2/conf.d/x1e80100
  mkdir -p $d
  cp ${book4}/userspace/audio/ucm2/Samsung-GalaxyBook4Edge.conf \
     ${book4}/userspace/audio/ucm2/Samsung-GalaxyBook4Edge-HiFi.conf $d/
  ${lib.optionalString (cardLongName != null) ''
    cp $d/Samsung-GalaxyBook4Edge.conf "$d/${cardLongName}.conf"
  ''}
''
