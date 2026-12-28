// 128 x 128 each, white on nothing. K = cut out of the shape.
const W='fill="#fff"', K='fill="#000"';
const sword=(r)=>`<g transform="rotate(${r} 64 64)"><path ${W} d="M64 4 L72 16 V80 H56 V16 Z"/><path ${K} d="M62.6 18 H65.4 V78 H62.6Z"/><path ${W} d="M40 80 H88 V90 H40Z"/><path ${W} d="M59 90 H69 V108 H59Z"/><circle ${W} cx="64" cy="113" r="8"/></g>`;
const kernel=(x,y,r)=>`<g transform="translate(${x} ${y}) rotate(${r})"><path ${W} d="M0 15 C-11 6 -10 -8 0 -17 C10 -8 11 6 0 15Z"/></g>`;
module.exports=[
['Village',`<path ${W} d="M64 14 L118 62 H104 V112 H24 V62 H10 Z"/><path ${W} d="M86 18 H100 V46 H86Z"/><path ${K} d="M52 112 V84 C52 70 76 70 76 84 V112Z"/><path ${K} d="M57 48 H71 V60 H57Z"/>`],
['Smith',`<path ${W} d="M40 32 H116 V50 C98 52 86 62 84 76 H90 L104 94 V108 H34 V94 L48 76 H54 C54 66 46 59 36 57 C22 54 12 46 8 36 H40 Z"/>`],
['Store',`<path ${W} d="M44 14 C54 20 58 10 64 14 C70 10 74 20 84 14 L78 34 H50 Z"/><path ${W} d="M46 40 H82 C104 54 114 74 114 90 C114 108 100 116 64 116 C28 116 14 108 14 90 C14 74 24 54 46 40Z"/><circle ${K} cx="64" cy="80" r="22"/><circle ${W} cx="64" cy="80" r="16"/><path ${K} d="M64 69 L72 80 L64 91 L56 80Z"/>`],
['Auction',`<g transform="rotate(-42 58 50)"><path ${W} d="M34 26 H82 V74 H34Z"/><path ${W} d="M22 20 H32 V80 H22Z M84 20 H94 V80 H84Z"/></g><g transform="rotate(-42 58 50)"><path ${W} d="M52 76 H64 V134 C64 142 52 142 52 134Z"/></g><path ${W} d="M12 98 H66 V106 H74 V118 H4 V106 H12Z"/>`],
['Board',`<path ${W} d="M20 12 H30 V22 H98 V12 H108 V22 H116 V82 H108 V118 H98 V82 H30 V118 H20 V82 H12 V22 H20Z"/><path ${K} d="M24 32 H58 V72 H24Z M68 32 H104 V58 H68Z"/><path ${W} d="M30 38 H52 V66 H30Z M74 38 H98 V52 H74Z"/><path ${K} d="M35 45 H47 V49 H35Z M35 54 H47 V58 H35Z M79 43 H93 V47 H79Z"/>`],
['Yard',sword(45)+`<g><path ${K} d="M52 40 L40 52 L76 88 L88 76Z"/></g>`+sword(-45)],
['Furnace',`<path ${W} d="M68 6 C74 30 104 44 104 78 C104 102 88 120 64 120 C40 120 24 102 24 80 C24 62 34 52 40 40 C44 48 46 52 52 56 C50 38 54 20 68 6Z"/><path ${K} d="M66 62 C70 74 84 80 84 94 C84 106 76 112 65 112 C54 112 46 105 46 94 C46 86 50 82 53 76 C56 80 58 82 61 83 C60 75 62 68 66 62Z"/>`],
['Farm',`<path ${W} d="M60 46 H68 V122 H60Z"/>`+kernel(64,20,0)+[0,1,2].map(i=>kernel(43,44+i*24,-38)+kernel(85,44+i*24,38)).join('')],
['Woods',`<g transform="rotate(38 64 64)"><path ${W} d="M58 2 H70 V126 H58Z"/><path ${K} d="M54 14 H58 V52 H54Z"/><path ${W} d="M76 18 H52 C44 18 34 12 24 4 C12 22 12 46 24 64 C34 54 44 48 52 48 H76Z"/><path ${W} d="M76 20 H84 V46 H76Z"/></g>`],
['Pier',`<path ${W} d="M6 64 C22 34 56 26 84 48 L118 26 C110 50 110 78 118 102 L84 80 C56 102 22 94 6 64Z"/><circle ${K} cx="34" cy="57" r="6"/><path ${K} d="M50 40 C60 54 60 74 50 88 L56 88 C68 74 68 54 56 40Z"/>`],
['Quarry',`<g transform="rotate(45 64 64)"><path ${W} d="M58 14 H70 V126 H58Z"/><path ${W} d="M64 6 C92 6 112 20 122 46 C106 32 88 28 72 28 H56 C40 28 22 32 6 46 C16 20 36 6 64 6Z"/></g>`],
['Cavern',`<path ${W} d="M64 6 L84 34 V104 L64 120 L44 104 V34Z"/><path ${W} d="M20 50 L36 66 V112 L30 116 L10 102 V66Z"/><path ${W} d="M108 58 L118 74 V102 L98 116 L92 112 V72Z"/><path ${K} d="M62 22 H66 V108 H62Z M50 37 L63 42 V46 L50 41Z M78 37 L65 42 V46 L78 41Z"/>`],
['Castle',`<path ${W} d="M22 10 H38 V24 H54 V10 H74 V24 H90 V10 H106 V46 L96 56 V104 H110 V118 H18 V104 H32 V56 L22 46Z"/><path ${K} d="M48 118 V88 C48 68 80 68 80 88 V118Z M59 40 H69 V56 H59Z"/>`],
['Dungeon',`<path ${W} d="M64 8 C98 8 116 30 116 56 C116 72 108 84 96 90 V112 H84 V100 H76 V116 H52 V100 H44 V112 H32 V90 C20 84 12 72 12 56 C12 30 30 8 64 8Z"/><path ${K} d="M28 56 C30 46 50 46 54 58 C54 74 32 78 28 56Z M100 56 C98 46 78 46 74 58 C74 74 96 78 100 56Z M64 74 L71 88 H57Z"/>`],
];
