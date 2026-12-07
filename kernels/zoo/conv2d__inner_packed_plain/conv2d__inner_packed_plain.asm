{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set width = cr.width ~ '.L' %}
{% set w = in0_d3 %}
{% set batched = w in [8, 16] and in0_d2 % 4 == 0 and tap_count % 2 == 0 and act_out0 | default('identity') == 'identity' %}
{% set center_slot = 'LR2' if w == 8 else 'LR13' %}
{% set index = 'LR5' if w == 8 else 'LR11' %}

{% macro set_index(reg, slot, shift) %}
    SET {{ reg }} {{ slot }} ;;
{% if shift %}
    {{ 'INC' if shift > 0 else 'DEC' }} {{ reg }} {{ shift | abs }} ;;
{% endif %}
{% endmacro %}

{# The middle vertical tap uses the original packed row. The outer
   taps combine one half of that row with one half of its neighbor. #}
{% macro gather(ky, kx, half=0) %}
{% set tag = ky ~ '_' ~ kx ~ '_' ~ half %}
{% set delta = 96 if batched and not half else 0 %}
{% set mask_base = 10 if delta else 0 %}
{% set mask = (7 if ky == 0 else 1 if ky == 1 else 4) + kx + mask_base %}
{% set tile_reg = 'LR15' if half else 'LR3' %}
{% if batched %}
    SET LR7 LR8 ;;
{% if half %}    INC LR7 1 ;;{% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ center_slot }} ;;
{% if ky != 1 %}
    BEQ {{ tile_reg }} {{ 'CR0' if ky == 0 else cr.last }} center_{{ tag }} ;;
    {{ 'DEC' if ky == 0 else 'INC' }} LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR14 ;;
{% endif %}
center_{{ tag }}:
{% endif %}
{% if w == 128 %}
    SET LR4 CR0 ; SET LR11 {{ center_slot if ky == 1 else 'LR14' }} ;;
    INC LR4 {{ 1 + kx }}{% if kx != 1 %} ; {{ 'DEC' if kx == 0 else 'INC' }} LR11 1{% endif %} ;;
    LD.MULT R0 LR4 {{ cr.masks }} ;;
{% if ky != 1 %}
    BEQ {{ tile_reg }} {{ 'CR0' if ky == 0 else cr.last }} zero_{{ tag }} ;;
{% endif %}
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% if ky != 1 %}
    BEQ CR0 CR0 store_{{ tag }} ;;
zero_{{ tag }}:
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% endif %}
{% elif w == 8 and ky != 1 %}
    SET LR4 CR0 ;;
    INC LR4 {{ 1 + kx + mask_base }} ;;
    LD.MULT R0 LR4 {{ cr.masks }} ;;
    {{ set_index(index, center_slot, kx - 1 - delta) }}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ADDBI LRD10 {{ delta + (8 if ky == 2 else 0) }} ; ADDBI LRD12 {{ delta + (8 if ky == 0 else 0) }} ;;
    MULT.RC.VV {{ index }} R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 0 ;;
    BEQ {{ tile_reg }} {{ 'CR0' if ky == 0 else cr.last }} reset_{{ tag }} ;;
    {{ set_index(index, 'LR14', kx - 1 - delta) }}
    ADDBI LRD10 {{ 8 if ky == 0 else -8 }} ; ADDBI LRD12 {{ -8 if ky == 0 else 8 }} ;;
    MULT.RC.VV {{ index }} R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 0 ;;
reset_{{ tag }}:
    SET LR10 LR9 ; SET LR11 LR9 ;;
    ADDBI LRD10 4 ;;
    SET LR10 LR9 ; SET LR12 LR9 ; SET LR13 LR11 ;;
{% else %}
{% if w == 64 %}
    SET {{ index }} {{ center_slot }} ; INC LR4 {{ mask }} ; INC LR1 1 ;;
    LD.MULT R0 LR4 {{ cr.masks }}{% if (ky - 1) * w + kx - 1 - delta %} ; {{ 'INC' if (ky - 1) * w + kx - 1 - delta > 0 else 'DEC' }} {{ index }} {{ ((ky - 1) * w + kx - 1 - delta) | abs }}{% endif %} ;;
{% else %}
    SET LR4 CR0 ;;
    INC LR4 {{ mask }} ;;
    LD.MULT R0 LR4 {{ cr.masks }} ;;
    {{ set_index(index, center_slot, (ky - 1) * w + kx - 1 - delta) }}
{% endif %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST{% if w == 64 and ky != 1 %} ; SET LR4 CR0{% endif %} ;;
{% if ky != 1 %}
    BEQ {{ tile_reg }} {{ 'CR0' if ky == 0 else cr.last }} store_{{ tag }}{% if w == 64 %} ; INC LR4 {{ (4 if ky == 0 else 7) + kx + mask_base }} ; SET LR11 LR14{% endif %} ;;
{% if w != 64 %}
    SET LR4 CR0 ;;
    INC LR4 {{ (4 if ky == 0 else 7) + kx + mask_base }} ;;
{% endif %}
    LD.MULT R0 LR4 {{ cr.masks }}{% if w == 64 %} ; {{ 'INC' if (1 - ky) * w + kx - 1 - delta > 0 else 'DEC' }} LR11 {{ ((1 - ky) * w + kx - 1 - delta) | abs }}{% endif %} ;;
{% if w != 64 %}
    {{ set_index('LR11', 'LR14', (1 - ky) * w + kx - 1 - delta) }}
{% endif %}
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% endif %}
{% endif %}
store_{{ tag }}:
    ACTIVATE.QUANTIZE identity {{ full if delta else width }} {{ qi }} {{ cr.patches }} LR1{% if w == 64 %} ; SET LR4 CR0{% endif %} ;;
{% if w != 64 %}    INC LR1 1 ;;{% endif %}
{% endmacro %}

{# Two independent NX8 rows per tap. Windows cross the slot boundary
   so each half keeps its own quantization metadata. #}
{% macro pair_mac(index, next_a, next_b, branch='') %}
    MULT.RC.VE {{ index }} LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1{% if next_a %} ; LD.MULT.CYCLIC LR4 {{ cr.patches }} {{ next_a }} ; INC LR4 1{% endif %} ;;
    MULT.RC.VE {{ index }} LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1{% if next_b %} ; LD.MULT.CYCLIC LR4 {{ cr.patches }} {{ next_b }} ; INC LR4 1{% endif %} {{ branch }} ;;
{% endmacro %}

{% macro reduce_panel(count, tag, limit) %}
{% if batched %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR12 LR13 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; DEC LR7 1 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR0 ; INC LR5 1 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR4 1 ;;
{% if count > 2 %}
mac_{{ tag }}:
    {{ pair_mac('LR11', 'LR14', 'LR2') }}
    {{ pair_mac('LR15', 'LR0', 'LR13', '; BLT.S LR7 ' ~ limit ~ ' mac_' ~ tag) }}
{% endif %}
    {{ pair_mac('LR11', 'LR14', 'LR2') }}
    {{ pair_mac('LR15', '', '') }}
{% else %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR12 LR13 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; DEC LR7 1 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR5 1 ;;
{% if count > 1 %}
mac_{{ tag }}:
    MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; BLT.S LR7 {{ limit }} mac_{{ tag }} ;;
{% endif %}
    MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ;;
{% endif %}
{% endmacro %}

{# A 64-wide tile fills all 128 lanes. Stream one patch per coefficient;
   the lookahead reads one extra row but never multiplies it. #}
{% macro compact_panel(count, tag) %}
    SET LR7 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR7 {{ count - 2 }} ; DEC LR12 1 ; INC LR5 1 ;;
compact_{{ tag }}:
    MULT.RC.VE LR13 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR4 1 ; BLT.S LR12 LR7 compact_{{ tag }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 255 ;;
    INC LR14 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR13 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR14 ;;
    SET LR15 LR14 ;;
    INC LR15 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR15 ;;
tile:
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR8 LR3 ;;
{% if w == 64 %}    DEC LR1 1 ;;{% endif %}
{% if w == 8 %}
    {{ set_index('LR2', 'LR0', 128) }}
    SET LR10 LR9 ; SET LR11 LR9 ;;
    ADDBI LRD10 4 ;;
    SET LR10 LR9 ; SET LR12 LR9 ; SET LR13 LR11 ;;
{% endif %}
{% if batched %}
    SET LR15 LR3 ;;
    INC LR15 1 ;;
{% endif %}
channel:
{% if batched %}
{% for y in range(3) %}
{% for x in range(3) %}
    {{ gather(y, x) }}
    {{ gather(y, x, 1) }}
{% endfor %}
{% endfor %}
{% else %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} {{ center_slot }} ; SET LR7 LR8{% if w == 64 %} ; SET LR4 CR0{% endif %} ;;
    BEQ LR3 CR0 top ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR14 ;;
top:
{% for x in range(3) %}{{ gather(0, x) }}{% endfor %}
{% for x in range(3) %}{{ gather(1, x) }}{% endfor %}
    BEQ LR3 {{ cr.last }} bottom ;;
    SET LR7 LR8 ;;
    INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR14 ;;
bottom:
{% for x in range(3) %}{{ gather(2, x) }}{% endfor %}
{% endif %}
    ADD LR8 LR8 {{ cr.tiles }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} channel ;;

{% set tail = tap_count % 128 %}
    SET LR5 CR0 ; SET LR8 CR0{% if w != 8 %} ; SET LR9 CR0{% endif %} ;;
{% if w == 8 %}    SET LR13 LR2 ;;{% endif %}
    SET LR10 LR3 ;;
    INC LR8 {{ 124 if batched else 126 }} ;;
{% if w != 8 and tail > (4 if batched else 2) %}    INC LR9 {{ tail - (4 if batched else 2) }} ;;{% endif %}
{% if batched %}
    {{ set_index('LR2', 'LR14', 128) }}
    {{ set_index('LR11', 'LR0', 96) }}
    {{ set_index('LR15', 'LR14', 96) }}
{% endif %}
output_channel:
{% if w in [64, 128] %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    INC LR7 127 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% if panels %}
{% if panels <= 8 %}
{% for p in range(panels) %}
    {{ compact_panel(126, 'full_' ~ p) }}
{% endfor %}
{% else %}
compact_full_loop:
    {{ compact_panel(126, 'full') }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.panels }} compact_full_loop ;;
{% endif %}
{% endif %}
{% if tap_count % 126 %}
    {{ compact_panel(tap_count % 126, 'tail') }}
{% endif %}
{% else %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1{% if batched %} ; DEC LR4 1{% endif %} ;;
{% if panels %}
panel:
    {{ reduce_panel(128, 'full', 'LR8') }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.panels }} panel ;;
{% endif %}
{% if tail %}
{% if w == 8 %}
    SET LR6 CR0 ;;
{% if tail > (4 if batched else 2) %}    INC LR6 {{ tail - (4 if batched else 2) }} ;;{% endif %}
{% endif %}
    {{ reduce_panel(tail, 'tail', 'LR6' if w == 8 else 'LR9') }}
{% endif %}
{% endif %}
{% if batched %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width }} {{ qo }} {{ cr.out0 }} LR10 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 on on LR0 ; INC LR10 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.patches }} LR1 ;;
    SET LR7 CR0 ;;
    INC LR7 32 ;;
    LD.MULT.CYCLIC LR1 {{ cr.patches }} LR0 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width }} {{ qo }} {{ cr.out0 }} LR10 ;;
    DEC LR10 1 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width }} {{ qo }} {{ cr.out0 }} LR10 ;;
{% endif %}
    ADD LR10 LR10 {{ cr.tiles }} ;;
    BLT.S LR5 {{ cr.weight_rows }} output_channel ;;
    INC LR3 {{ 2 if batched else 1 }} ;;
    BLT.S LR3 {{ cr.tiles }} tile ;;
    HALT ;;
