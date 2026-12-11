{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.scratchcfg ~ '.L' %}
{% set qt = cr.scratchcfg ~ '.H' %}
{% set phase = in0_d3 % 16 %}
{% set padded = padding == 1 and phase == 0 %}
{% set single = not padded and out0_d2 == 1 and out0_d3 <= 125 %}

{# Process two overlapping horizontal vectors per scanline. For a valid
   window the first vector starts at -3 minus the packed row's phase.
   The three vertical taps then differ by at most four lanes modulo 16. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR5 CR0 ;;
scanline:
    SET LR15 CR0 ; SET LR4 CR0 ;;
{% if padded %}
    DEC LR4 1 ;;
{% else %}
    DEC LR4 3 ;;
{% if phase %}
    SET LR14 LR3 ; SET LR12 CR0 ;;
    INC LR12 9 ;;
phase_div:
    BLT.S LR14 LR12 phase_rem ;;
    DEC LR14 9 ; B phase_div ;;
phase_rem:
    ADD LR14 LR14 LR14 ;;
    INC.MODP2 LR14 CR0 4 ;;
    SUB LR4 LR4 LR14 ;;
{% endif %}
{% endif %}
vector:
    SET LR7 LR1 ; LD.MULT R0 LR1 {{ cr.weights }} ; SET LR12 CR0 ; SET LR6 LR3 ;;
{% if padding %}
    DEC LR6 {{ padding }} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.EE LR12 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
vertical:
{% if padding %}
    BLT.S LR6 CR0 skip_vertical ;;
    BGE.S LR6 {{ cr.shape }}.H skip_vertical ;;
{% endif %}
    SET LR8 CR0 ; SET LR14 LR6 ; SET LR12 CR0 ;;
    INC LR12 9 ;;
pack_div:
    BLT.S LR14 LR12 pack_rem ;;
    DEC LR14 9 ; ADD LR8 LR8 {{ cr.packcfg }}.L ; B pack_div ;;
pack_rem:
    SET LR10 LR4 ;;
width_mul:
    BZ LR14 width_done ;;
    ADD LR10 LR10 {{ cr.shape }}.L ; DEC LR14 1 ; B width_mul ;;
width_done:
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BGE.S LR10 CR0 row_div ;;
    ADD LR10 LR10 LR12 ; DEC LR8 1 ; B row_rem ;;
row_div:
    BLT.S LR10 LR12 row_rem ;;
    DEC LR10 128 ; INC LR8 1 ; B row_div ;;
row_rem:
    ADD LR9 LR8 CR1 ;;
    ADD LR13 LR9 CR1 ;;
    BGE.S LR8 CR0 first_in_bounds ;;
    SET LR8 CR0 ;;
first_in_bounds:
    BLT.S LR9 {{ cr.stepc }} second_in_bounds ;;
    SET LR9 LR8 ;;
second_in_bounds:
    BLT.S LR13 {{ cr.stepc }} third_in_bounds ;;
    SET LR13 LR9 ;;
third_in_bounds:
    SET LR11 CR0 ; SET LR12 CR0 ;;
{% macro products(tag, edge) %}
{% if not padded %}
{% set groups = (cin + 31) // 32 %}
{% set rem = cin % 32 %}
    SET LR11 CR0 ;;
weight_group_{{tag}}:
    LD.MULT R0 LR7 {{ cr.weights }} ; SET LR12 CR0 ; INC LR11 1 ; SET LR14 CR0 ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.weights }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ;;
{% for c in range([32,cin]|min) %}
{% if rem and c == rem %}
    SET LR14 CR0 ;;
    INC LR14 {{ groups }} ;;
    BEQ LR11 LR14 group_done_{{tag}} ;;
    SET LR14 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ;;
{% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; INC LR14 128 ; ADD LR8 LR8 {{ cr.stepc }} ;;
{% for k in range(3) %}
    MULT.RC.VE LR10 LR12 0 LR15 {{ full }} {{ qi }} ; ACC.ADD {% if k > 0 %}; DEC LR12 127 ; INC LR10 1{% else %}; INC LR14 128 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR14 {% if c > 0 %}; DEC LR12 127 ; DEC LR10 2{% endif %}{% endif %} ;;
    MULT.RC.VE LR10 LR12 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 128 {% if k == 0 %}; ADD LR13 LR13 {{ cr.stepc }} ; ADD LR9 LR9 {{ cr.stepc }}{% elif k == 2 %}; SET LR14 CR0 {% if c + 1 < [32,cin]|min and (not rem or c + 1 != rem) %}; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
group_done_{{tag}}:
    DEC LR10 2 ; INC LR7 1 ;;
    SET LR14 CR0 ;;
{% if groups > 1 %}
    INC LR14 {{ groups }} ;;
    BLT.S LR11 LR14 weight_group_{{tag}} ;;
{% endif %}
{% else %}
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.weights }} ;;
input_channel_{{ tag }}:
    SET LR14 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR14 ;;
    INC LR14 128 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    INC LR14 128 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR14 ;;
    SET LR14 CR0 ;;
{% if edge %}
    {{ 'INC' if edge == 1 else 'DEC' }} LR14 1 ;;
{% endif %}
{% for k in range(3) %}
{% set mask = 'LR14' if (edge == 1 and k == 0) or (edge == -1 and k == 2) else 'LR15' %}
    MULT.RC.VE LR10 LR12 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD {% if k == 0 %}; ADD LR8 LR8 {{ cr.stepc }}{% else %}; DEC LR12 127 ; INC LR10 1{% endif %} ;;
    MULT.RC.VE LR10 LR12 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 128 {% if k == 0 %}; ADD LR9 LR9 {{ cr.stepc }}{% elif k == 1 %}; ADD LR13 LR13 {{ cr.stepc }}{% else %}; BGE.S LR11 {{ cr.channels }}.L done_{{ tag }}{% endif %} ;;
{% endfor %}
    DEC LR12 127 ; INC LR11 1 ; DEC LR10 2 ;;
    SET LR14 CR0 ;;
    INC LR14 96 ;;
    BLT.S LR12 LR14 input_channel_{{ tag }} ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ; SET LR12 CR0 ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.weights }} ; B input_channel_{{ tag }} ;;
done_{{ tag }}:
    INC LR7 1 ;;
{% endif %}
{% endmacro %}
{% if padded %}
    BLT.S LR4 CR0 input_channel_left ;;
    {{ products('right', -1) }}
    B next_vertical ;;
    {{ products('left', 1) }}
    B next_vertical ;;
{% else %}
    SET LR14 CR0 ;;
    {{ products('valid', 0) }}
{% endif %}
{% if padding %}
    B next_vertical ;;
skip_vertical:
    INC LR7 {{ 2 * ((cin + 31) // 32) }} ;;
{% endif %}
next_vertical:
    SET LR14 LR3 ; INC LR6 1 ;;
    INC LR14 {{ 3 - padding }} ;;
    BLT.S LR6 LR14 vertical ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qt }} {{ cr.tile }} LR5 ; ADD LR14 LR5 {{ cr.packcfg }}.H ;;
    LD.MULT.CYCLIC LR5 {{ cr.tile }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qt }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qt }} {{ cr.tile }} LR14 ;;
{% if not single %}
    INC LR5 1 ; BGE.S LR4 CR0 next_scanline ;;
{% if padded %}
    SET LR4 {{ cr.shape }}.L ;;
    DEC LR4 129 ; B vector ;;
{% else %}
    INC LR4 128 ; B vector ;;
{% endif %}
next_scanline:
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.outshape }}.H scanline ;;

{# Transpose the completed channel, gathering one height lane per word.
   LR6 tracks the 16-lane phase and resets at each nine-row pack. #}
    SET LR3 CR0 ;;
{% if not padded and out0_d2 <= 8 %}
{% set destinations = ['LR4','LR5','LR6','LR7','LR11','LR12','LR15','LR15'] %}
{% set fixed = out0_d2 <= 6 %}
{% if fixed %}
{% for y in range(out0_d2) %}
    SET {{destinations[y]}} CR0 ;;
    {% if y %}INC {{destinations[y]}} {{y}} ;;{% endif %}
{% endfor %}
{% endif %}
{% set cuts = namespace(items=[0, out0_d3]) %}
{% for y in range(out0_d2) %}
{% set cut = 125 - (y % 9 * phase) % 16 %}
{% if 0 < cut < out0_d3 and cut not in cuts.items %}
{% set cuts.items = cuts.items + [cut] %}
{% endif %}
{% endfor %}
{% set cuts = cuts.items | sort %}
{% for region in range(cuts | length - 1) %}
    SET LR14 CR0 ;;
    INC LR14 {{ cuts[region + 1] - 1 }} ;;
column_region_{{region}}:
    SET LR9 CR0 ; SET LR4 CR0 ; SET LR8 LR3 ;;
    {% if cuts[region] >= 125 %}INC LR9 1 ; {% endif %}LD.MULT R0 LR9 {{ cr.tile }} ;;
{% for y in range(out0_d2) %}
{% set shift = 3 + (y % 9 * phase) % 16 %}
{% set bank = 1 if cuts[region] + shift >= 128 else 0 %}
{% set r = 'LR8' if y % 2 == 0 else 'LR10' %}
{% set next = 'LR10' if y % 2 == 0 else 'LR8' %}
{% set dest = destinations[y] if fixed else 'LR4' %}
{% if y > 0 and not fixed %}INC LR4 1 ;;{% endif %}
    MULT.EE {{ r }} CR1 0 LR15 {{ full }} {{ qt }} ; AGG.SUM.FIRST {{dest}} {{ cr.tail }}.H ; {{ 'DEC' if bank else 'INC' }} {{r}} {{128 - shift if bank else shift}}
    ; ADD LR13 LR9 {{ cr.packcfg }}.H ; LD.MULT R0 LR13 {{ cr.tile }} ;;
    MULT.EE {{r}} CR1 0 LR15 {{ full }} {{ qt }} ; AGG.SUM {{dest}} {{ cr.tail }}.H
{% if not loop.last %}
{% set nextbank = 1 if cuts[region] + 3 + ((y+1) % 9 * phase) % 16 >= 128 else 0 %}
    ; SET {{next}} LR3 ; INC LR9 {{ 2 + nextbank - bank }} ; LD.MULT R0 LR9 {{ cr.tile }}
{% else %}
    ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR2
{% endif %}
    ;;
{% endfor %}
    INC LR2 1 ; INC LR3 1 ; BLT.S LR3 LR14 column_region_{{region}} ;;
{% endfor %}
{% else %}
column:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR10 LR3 ;;
{% if padded %}
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR3 LR14 gather ;;
    SUB LR10 LR10 {{ cr.shape }}.L ; INC LR5 1 ;;
    INC LR10 128 ;;
{% else %}
    INC LR10 3 ;;
{% endif %}
gather:
{% if padded %}
    SET LR8 LR10 ; LD.MULT R0 LR5 {{ cr.tile }} ;;
{% else %}
    ADD LR8 LR10 LR6 ; SET LR9 LR5 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR8 LR14 gather_load ;;
    INC LR9 1 ; DEC LR8 128 ;;
gather_load:
    LD.MULT R0 LR9 {{ cr.tile }} ;;
{% endif %}
    MULT.EE LR8 CR1 0 LR15 {{ full }} {{ qt }} ; AGG.SUM.FIRST LR4 {{ cr.tail }}.H ; ADD LR13 {{ 'LR5' if padded else 'LR9' }} {{ cr.packcfg }}.H ; LD.MULT R0 LR13 {{ cr.tile }} ;;
    MULT.EE LR8 CR1 0 LR15 {{ full }} {{ qt }} ; AGG.SUM LR4 {{ cr.tail }}.H ; INC LR5 2 ; INC.MODP2 LR11 CR1 7 ; BGE.S LR4 {{ cr.outshape }}.H column_tail ;;
    INC LR4 1 ; BNZ LR11 gather_next ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
gather_next:
{% if not padded and phase %}
    SET LR14 CR0 ;;
    INC LR14 8 ;;
    INC LR7 1 ; INC LR6 2 ; BLT.S LR7 LR14 gather_phase ;;
    SET LR6 CR0 ; SET LR7 CR0 ; B gather ;;
gather_phase:
    INC.MODP2 LR6 CR0 4 ;;
{% endif %}
    B gather ;;
column_tail:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.outshape }}.L column ;;
{% endif %}
    ADD LR1 LR1 {{ cr.weightstep }} ; INC LR0 1 ; BLT.S LR0 {{ cr.channels }}.H channel ;;
    HALT ;;
