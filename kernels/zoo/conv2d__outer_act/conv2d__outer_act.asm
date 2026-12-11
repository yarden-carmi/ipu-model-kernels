{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = 1 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set packed_weights = padding == 0 and kh == 3 and kw == 3 and in0_d2 <= 128 and cout <= 64 and cin >= 4 and cin % 2 == 0 %}
{# Valid unit-stride windows never leave the input. Track their packed
   row and lane directly rather than dividing the x coordinate per tap. #}
{% set rolling = pack > 1 and padding == 0 and stride == 1 %}
{% set paired_y = padding == 0 and stride == 1 and kh == 3 and kw == 3 and in0_d2 <= 128 and cout == 64 and out0_d2 % 2 == 0 %}

{# Each scalar contributes to both adjacent outputs in the overlap of
   their windows. The cyclic weight row contains one vector per output. #}
{% macro paired_sweep(x) %}
    SET LR9 LR7 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
paired_ci_{{x}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR2 ;;
    {% for y in range(4) %}
    {% for digit in range(2) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {% if digit == 0 and y == 0 %}; ADD LR9 LR9 {{ cr.stepc }}{% endif %} {% if digit == 1 and y < 3 %}; INC LR11 1{% endif %} {% if digit == 1 and y == 3 %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L paired_ci_{{x}}{% endif %} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% if paired_y %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.output_ends }}.L ; SET LR6 CR0 ;;
    INC LR6 64 ; DEC LR1 1 ;;
paired_row:
    SET LR8 CR0 ;;
paired_pixel:
    SET LR5 CR0 ; SET LR7 LR8 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
    {% for x in range(3) %}
    {{ paired_sweep(x) }}
    {% if not loop.last %}INC LR7 1 ;;{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.packing }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.packing }} LR0 ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.output_ends }}.L paired_pixel ;;
    ADD LR1 LR1 LR8 ; ADD LR4 LR4 LR8 ; INC LR2 2 ;;
    BLT.S LR2 {{ cr.output_ends }}.H paired_row ;;
    HALT ;;
{% else %}

{% macro advance_packed(tag, row, lane) %}
    INC {{ lane }} {{ in0_d2 }} ;;
    BLT.S {{ lane }} {{ cr.interior_end }}.H phase_{{ tag }} ;;
    SET {{ lane }} CR0 ; INC {{ row }} 1 ;;
phase_{{ tag }}:
{% endmacro %}

{# Stream one output-channel vector of weights per word. Each R0 load
   supplies all the vertical samples for one input channel and x tap. #}
{% macro packed_pair(tag, final) %}
    {% for bank in range(2) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR11 {{ 'LR14' if bank == 0 else 'LR15' }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR6 ;;
    MULT.RC.VE LR6 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR4 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR10 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR6 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR6 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {% if bank == 0 or not final %}; ADD LR9 LR9 {{ cr.stepc }} ; LD.MULT {{ 'R1' if bank == 0 else 'R0' }} LR9 {{ cr.in0 }}{% endif %} {% if bank == 1 and not final %}; INC LR12 2 ; BLT.S LR12 {{ cr.packing }}.H packed_ci_{{tag}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro vertical(tag, first, end) %}
{% if packed_weights %}
    SET LR9 LR4 ; SET LR14 LR2 ; SET LR12 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    INC LR4 64 ; INC LR6 128 ; INC LR10 192 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    SET LR15 LR14 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    INC LR15 128 ;;
packed_ci_{{tag}}:
    {{ packed_pair(tag, false) }}
    {{ packed_pair(tag, true) }}
{% elif cin == 3 and kh == 7 and in0_d2 > 128 and tag.endswith('_interior') %}
    {% for ci in range(3) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ; ADD LR13 LR9 CR1 ;;
    LD.MULT R1 LR13 {{ cr.in0 }} ;;
    {% for ky in range(7) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if ci == 2 and loop.last %}; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{ tag.replace('_interior', '') }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% elif cin == 3 and kh == 7 and padding == 0 and in0_d2 <= 128 %}
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {% for ci in range(3) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {% endfor %}
    {% endfor %}
{% else %}
{% if not (cin == 3 and kh == 7 and in0_d2 > 128 and tag.endswith('_interior')) %}
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ;;
{% if first %}
    INC LR14 {{ first }} ; INC LR5 {{ 2 * first }} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
ci_{{tag}}:
{% if cin == 64 and cout == 64 and in0_d3 == 162 and kh == 3 and kw == 3 and padding == 0 %}
{% for c in range(2) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 2 if c == 0 else 1 }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} {% if c == 0 and loop.last %}; INC LR12 1{% endif %} ;;
    {% if c == 1 %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endfor %}
{% else %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
{% if in0_d2 > 128 %}
    ADD LR13 LR9 CR1 ; LD.MULT R1 LR13 {{ cr.in0 }} ;;
{% endif %}
{% for ky in range(first, end) %}
{% if cin == 256 and cout == 256 and kh == 3 and kw == 3 and padding == 0 %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 if ky == 2 else 2 }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ; {% if ky != 2 and loop.last %}INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
    {% if ky == 2 %}MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}} ;;{% endif %}
{% else %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 if not loop.last else 1 + 2 * (kh - end + first) }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
{% endif %}
{% endfor %}
{% endif %}
{% if first %}
    DEC LR5 {{ 2 * first }} ;;
{% endif %}
{% endif %}
{% endmacro %}

{% macro generic_vertical(tag) %}
    SET LR9 LR4 ; SET LR12 CR0 ;;
generic_ci_{{tag}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR13 LR2 ; ADD LR11 LR6 LR2 ;;
{% if in0_d2 > 128 %}
    ADD LR14 LR9 CR1 ; LD.MULT R1 LR14 {{ cr.in0 }} ;;
{% endif %}
    ADD LR9 LR9 {{ cr.stepc }} ;;
{% for ky in range(kh) %}
    BLT.S LR13 CR0 omit_{{tag}}_{{ky}} ;;
    BGE.S LR13 {{ cr.bounds }}.L omit_{{tag}}_{{ky}} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; B next_y_{{tag}}_{{ky}} ;;
omit_{{tag}}_{{ky}}:
    INC LR5 1 ;;
next_y_{{tag}}_{{ky}}:
    INC LR5 1 {% if not loop.last %}; INC LR13 1 ; INC LR11 1{% else %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L generic_ci_{{tag}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% if rolling %}
    SET LR4 LR10 ; SET LR6 LR15 ;;
{% endif %}
{% if false %}
    SET LR4 CR0 ; SET LR15 LR3 ;;
fast_split_{{b}}:
    BLT.S LR15 LR10 fast_slot_{{b}} ;;
    SUB LR15 LR15 LR10 ; INC LR4 1 ; B fast_split_{{b}} ;;
fast_slot_{{b}}:
    SET LR6 CR0 ;;
    {% for i in range(19) %}
    BEQ LR15 CR0 fast_start_{{b}} ;;
    INC LR6 6 ; DEC LR15 1 ;;
    {% endfor %}
    B x_tap_{{b}} ;;
fast_start_{{b}}:
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ;;
    {% for i in range(3) %}INC LR9 210 ;;{% endfor %}
    SET LR5 CR0 ;;
    {% for i in range(4) %}INC LR5 255 ;;{% endfor %}
    INC LR5 137 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
fast_ci_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for x in range(3) %}
    {% for y in range(3) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if x == 0 and y == 0 %}; SUB LR9 LR9 {{ cr.stepc }}{% elif y > 0 %}; INC LR11 1{% else %}; INC LR11 4{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if x == 2 and y == 2 %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L fast_ci_{{b}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B store_{{b}} ;;
{% endif %}
x_tap_{{b}}:
{% if rolling %}
{% elif pack == 1 %}
    BLT.S LR7 CR0 omit_x_{{b}} ; SET LR6 CR0 ; SET LR4 LR7 ;;
    {% for i in range((in0_d2 + 127) // 128 - 1) %}ADD LR4 LR4 LR7 ;;{% endfor %}
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
{% else %}
    BLT.S LR7 CR0 omit_x_{{b}} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR15 LR7 ;;
{% if pack == 4 and in0_d3 == 322 %}
{% for n in [64, 32, 16, 8, 4, 2, 1] %}
    SET LR13 CR0 ;;
    INC LR13 {{ 4 * n if n < 64 else 128 }} ;;
{% if n == 64 %}
    ADD LR13 LR13 LR13 ;;
{% endif %}
    BLT.S LR15 LR13 split_skip_{{b}}_{{n}} ;;
    SUB LR15 LR15 LR13 ; INC LR4 {{n}} ;;
split_skip_{{b}}_{{n}}:
{% endfor %}
{% else %}
split_{{b}}:
    BLT.S LR15 LR10 slot_{{b}} ;;
    SUB LR15 LR15 LR10 ; INC LR4 1 ; B split_{{b}} ;;
slot_{{b}}:
{% endif %}
{% if pack > 32 %}
    SET LR6 CR0 ;;
lane_{{b}}:
{% endif %}
{% for i in range(pack-1 if pack <= 32 else 1) %}
    BEQ LR15 CR0 vertical_{{b}} ;;
    INC LR6 {{ in0_d2 }} ; DEC LR15 1 {% if pack > 32 %}; B lane_{{b}}{% endif %} ;;
{% endfor %}
vertical_{{b}}:
{% endif %}
{% if padding == 0 and in0_d2 <= 128 %}
    {{ vertical(b ~ '_valid', 0, kh) }}
{% elif kh == 7 and in0_d2 > 128 %}
{% if cin == 3 %}
    BNE LR10 CR0 edge_{{b}} ; ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% else %}
    BLT.S LR2 CR0 edge_{{b}} ;;
    BGE.S LR2 {{ cr.interior_end }}.L edge_{{b}} ;;
{% endif %}
    {{ vertical(b ~ '_interior', 0, kh) }}
{% if cin == 3 %}
    B store_{{b}} ;;
{% else %}
    B next_x_{{b}} ;;
{% endif %}
edge_{{b}}:
    {{ generic_vertical(b) }}
{% elif kh == 3 and padding == 1 and in0_d2 >= 2 and in0_d2 <= 128 %}
    BLT.S LR2 CR0 top_{{b}} ;;
    BGE.S LR2 {{ cr.ends }}.L bottom_{{b}} ;;
    {{ vertical(b ~ '_mid', 0, 3) }}
    B next_x_{{b}} ;;
top_{{b}}:
    {{ vertical(b ~ '_top', 1, 3) }}
    B next_x_{{b}} ;;
bottom_{{b}}:
    {{ vertical(b ~ '_bottom', 0, 2) }}
{% else %}
    {{ generic_vertical(b) }}
{% endif %}
    B next_x_{{b}} ;;
omit_x_{{b}}:
    ADD LR5 LR5 {{ cr.channels }}.H ;;
next_x_{{b}}:
{% if rolling %}
    {{ advance_packed('tap_' ~ b, 'LR4', 'LR6') }}
{% endif %}
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{b}} ;;
store_{{b}}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 {{ cr.packing }} ; DEC LR1 1 ;;
{% if padding %}
    DEC LR2 {{ padding }} ;;
{% endif %}
output_y:
{% if rolling %}
    SET LR10 CR0 ; SET LR15 CR0 ;;
{% endif %}
{% if cin == 3 and kh == 7 and in0_d2 > 128 %}
    SET LR10 CR1 ; BLT.S LR2 CR0 y_edge ;;
    BGE.S LR2 {{ cr.interior_end }}.L y_edge ;;
    SET LR10 CR0 ;;
y_edge:
{% endif %}
    SET LR3 CR0 ;;
{% if padding %}
    DEC LR3 {{ padding }} ;;
{% endif %}
output_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    {{ block(b) }}
{% endfor %}
{% if rolling %}
    {{ advance_packed('output', 'LR10', 'LR15') }}
{% endif %}
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L output_x ;;
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H output_y ;;
    HALT ;;
{% endif %}
