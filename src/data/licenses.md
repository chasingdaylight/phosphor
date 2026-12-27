# Third-Party Licenses

## ERFA (BSD 3-Clause)

The terms of the Moon's motion, `src/constants/lunar.zig`, are from ERFA 2.0.1, <https://github.com/liberfa/erfa>.

```text
Copyright (C) 2013-2021, NumFOCUS Foundation.
All rights reserved.

This library is derived, with permission, from the International
Astronomical Union's "Standards of Fundamental Astronomy" library,
available from http://www.iausofa.org.

The ERFA version is intended to retain identical
functionality to the SOFA library, but made distinct through
different function and file names, as set out in the SOFA license
conditions. The SOFA original has a role as a reference standard
for the IAU and IERS, and consequently redistribution is permitted only
in its unaltered state. The ERFA version is not subject to this
restriction and therefore can be included in distributions which do not
support the concept of "read only" software.

Although the intent is to replicate the SOFA API (other than replacement of
prefix names) and results (with the exception of bugs; any that are
discovered will be fixed), SOFA is not responsible for any errors found
in this version of the library.

If you wish to acknowledge the SOFA heritage, please acknowledge that
you are using a library derived from SOFA, rather than SOFA itself.


TERMS AND CONDITIONS

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1 Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.

2 Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

3 Neither the name of the Standards Of Fundamental Astronomy Board, the
   International Astronomical Union nor the names of its contributors
   may be used to endorse or promote products derived from this software
   without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS
IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED
TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A
PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED
TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## Zig (MIT)

The program contains parts of the standard library of Zig, <https://ziglang.org/>.

```text
The MIT License (Expat)

Copyright (c) Zig contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

## Vulkan registry (MIT)

`src/gpu/vk.zig` is made from the registry of the Vulkan API, `vk.xml`, <https://github.com/KhronosGroup/Vulkan-Headers>. It says: "Copyright 2015-2026 The Khronos Group Inc.", and may be used under Apache 2.0 or MIT. Phosphor uses it under MIT.

```text
MIT License

Copyright (c) 2015-2023 The Khronos Group Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

## IAU Catalog of Star Names (CC BY)

English names in `src/data/stars.csv` are from the IAU Catalog of Star Names, by the International Astronomical Union's Working Group on Star Names, <https://exopla.net/star-names/modern-iau-star-names/>, as it was in December 2026. Changed: only the names are taken, matched to the stars by catalog number and joined with those of other sources.

The meanings of the names, there and in `src/data/star_table/star_meanings.csv`, are shortened from the origins in the same catalog. It says that the names "belong to the public domain", and that its texts are under "a Creative Commons license (CC BY normally, with a few exceptions that are CC0)".

An earlier edition, <https://www.pas.rochester.edu/~emamajek/WGSN/IAU-CSN.txt>, says: "All IAU-produced products (Images, Videos, Texts) are released under Creative Commons Attribution (i.e. free to use in all perpetuity, world-wide, as long as the source is mentioned)". It names no version of the license; the current one is <https://creativecommons.org/licenses/by/4.0/>.

## IAU constellations (CC BY 4.0)

`src/data/boundaries.txt` is made from the constellation boundary files of the International Astronomical Union, <https://web.archive.org/web/20231230172026/https://www.iau.org/public/themes/constellations/>. Credit: IAU. Changed: points were added along the borders, and each border is there once. The Latin names and English descriptions in `src/data/constellations.csv` are from the same page; two of the descriptions were changed.

The IAU says, <https://web.archive.org/web/20231216044154/https://www.iau.org/copyright/>: "The images, videos and web texts on iau.org are released under the Creative Commons Attribution 4.0 International license", <https://creativecommons.org/licenses/by/4.0/>. The IAU does not endorse Phosphor.

## Wikidata (CC0)

Letters, numbers, spectral types and names of stars, and names of constellations, are from Wikidata, <https://www.wikidata.org/wiki/Wikidata:Licensing>. Its data are given to the public domain under Creative Commons CC0 1.0, <https://creativecommons.org/publicdomain/zero/1.0/>.

## Natural Earth (public domain)

The coastlines and lakes of the Earth. Made with Natural Earth. Its terms: <https://www.naturalearthdata.com/about/terms-of-use/>.

## IANA Time Zone Database (public domain)

The time zones, vendored fallback file from release 2026f. Its LICENSE file puts all but a few files of its code, which Phosphor does not use, in the public domain: <https://www.iana.org/time-zones>.

## NASA and USGS (public domain or public use permitted)

NASA content generally is not subject to copyright in the United States, and NASA asks to be acknowledged as the source: <https://www.nasa.gov/nasa-brand-center/images-and-media/>. NASA does not endorse Phosphor.

NASA's report server lists these as "Public Use Permitted":

- SAO Star Catalog: <https://ntrs.nasa.gov/citations/19660017606> and the three parts after it; the documentation of its machine-readable version, <https://ntrs.nasa.gov/citations/19910021722>.
- SKYMAP System Description: <https://ntrs.nasa.gov/citations/19830009159>.
- The documentation of the machine-readable versions of the Henry Draper Catalogue, <https://ntrs.nasa.gov/citations/19860007476>, the parallaxes, <https://ntrs.nasa.gov/citations/19820023286>, the General Catalogue, <https://ntrs.nasa.gov/citations/19840015352>, and the 4th edition of the Bright Star Catalogue, <https://ntrs.nasa.gov/citations/19820022323>.

The drawings acknowledge:

- Maria of the Moon: NASA's Scientific Visualization Studio.
- Craters of the Moon: Gazetteer of Planetary Nomenclature, International Astronomical Union (IAU) Working Group for Planetary System Nomenclature and U.S. Geological Survey. Public domain, by the metadata in the download.
- Milky Way: COBE team, NASA. Public domain, by SkyView's description of the survey.
- Gamma-ray sky: EGRET instrument team, NASA Goddard Space Flight Center. Public domain, by SkyView's description of the survey.
- Infrared sky: original IRAS data NASA/JPL IPAC; Miville-Deschenes and Lagache 2005, ApJS 157, 302. Public, by SkyView's description of the survey.
- These three maps: NASA's SkyView virtual observatory, <https://skyview.gsfc.nasa.gov/>, developed under the auspices of HEASARC at the NASA/GSFC Astrophysics Science Division.
- X-ray and radio sources: "This research has made use of data and/or software provided by the High Energy Astrophysics Science Archive Research Center (HEASARC), which is a service of the Astrophysics Science Division at NASA/GSFC." The pages of the two catalogs state no terms and no restriction. The radio sources are those of White and Becker 1992, ApJS 79, 331.

## Older works (public domain in the United States)

Published before 1931: Star-Names and Their Meanings (Allen 1899), the Henry Draper Catalogue, the Revised Harvard Photometry and the Second Catalogue of Variable Stars.

Published from 1931 to 1963, and in the public domain because the copyright was not renewed: the General Catalogue of 33342 Stars, the General Catalogue of Trigonometric Stellar Parallaxes and the General Catalogue of Stellar Radial Velocities. Renewals were looked for in the Copyright Office's records as transcribed by the New York Public Library, <https://github.com/NYPL/cce-renewals>, by title and author, in the three years in which one could have been filed. None is on record.

## JPL (no terms stated)

The orbits of the planets, their moons, the asteroids and the comets. JPL states no terms for them and asks for this citation: "NASA/JPL Solar System Dynamics. Data retrieved on 2026-12-25. Approximate Positions of the Planets; Planetary Satellite Mean Elements; Small-Body Database Lookup; Horizons System. https://ssd.jpl.nasa.gov".

## Other data (no terms stated)

- The strengths of three radio sources, which are measurements: Baars, Genzel, Pauliny-Toth and Witzel 1977, A&A 61, 99.
- The Bright Star Catalogue, 5th edition: pairs of catalog numbers, which are facts, and names of stars from its remarks.
- The Photoelectric Catalogue: magnitudes, which are measurements, in the Publications of the United States Naval Observatory, second series, volume 21 (1968), a publication of the U.S. government.
- The IAU's abbreviations of the constellations and its precession of 2006: published standards.
- The unnamed asteroids and comets, which are as a Digistar II has them.

The star catalogs came through VizieR, which gives no license of its own: it says that commercial use depends on where each catalog is from, <https://cds.unistra.fr/vizier-org/licences_vizier.html>.

The terms of all data were read in December 2026.
