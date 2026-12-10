{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = [1, 128 // in0_d2] | max %}
{% set ob = (out0_d1 + 127) // 128 %}
{% if padding == 0 and stride == 1 and kh == 3 and kw == 3 and pack >= 4 %}
{# Walk the packed column slots with the pixel loop. Most windows use a
   single activation row per channel; the last two slots straddle rows. #}
{% macro packed_ci(b, split) %}
ci_{{ b }}_{{ split }}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR11 LR6 LR2 ; ADD LR13 LR8 LR2 ; ADD LR14 LR10 LR2 ;;
{% if split %}
    ADD LR15 LR9 CR1 ; LD.MULT R1 LR15 {{ cr.in0 }} ;;
{% endif %}
{% for sel in ['LR11', 'LR13', 'LR14'] %}
{% set last_col = loop.last %}
{% set first_col = loop.first %}
{% for ky in range(3) %}
    MULT.RC.VE LR0 {{ sel }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if not loop.first %}; INC {{ sel }} 1{% elif first_col %}; ADD LR9 LR9 {{ cr.stepc }}{% endif %} ;;
    MULT.RC.VE LR0 {{ sel }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last and last_col %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{ b }}_{{ split }}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% macro packed_block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR9 LR4 ; SET LR12 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    BGE.S LR10 {{ cr.packing }} ci_{{ b }}_1 ;;
    {{ packed_ci(b, 0) }}
    B store_{{ b }} ;;
    {{ packed_ci(b, 1) }}
store_{{ b }}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
packed_y:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
packed_x:
    SET LR5 CR0 ; SET LR8 LR6 ; SET LR10 LR6 ;;
    INC LR8 {{ in0_d2 }} ; INC LR10 {{ 2 * in0_d2 }} ;;
{% if pack * in0_d2 < 128 %}
    BLT.S LR10 {{ cr.packing }} wrap_done ;;
    INC LR10 {{ 128 - pack * in0_d2 }} ;;
    BLT.S LR8 {{ cr.packing }} wrap_done ;;
    INC LR8 {{ 128 - pack * in0_d2 }} ;;
wrap_done:
{% endif %}
{% for b in range(ob) %}
    {{ packed_block(b) }}
{% endfor %}
    BGE.S LR3 {{ cr.output_ends }}.L packed_next_y ; INC LR3 1 ; INC LR6 {{ in0_d2 }} ;;
    BLT.S LR6 {{ cr.packing }} packed_x ;;
    SET LR6 CR0 ; INC LR4 1 ; B packed_x ;;
packed_next_y:
    INC LR2 1 ; BLT.S LR2 {{ cr.output_ends }}.H packed_y ;;
    HALT ;;
{% else %}

{# Stream one output-channel vector of weights per word. Each R0 load
   supplies all the vertical samples for one input channel and x tap. #}
{% macro vertical(tag, first, end) %}
{% if cin == 3 and kh == 7 and in0_d2 > 128 and tag.endswith('_interior') %}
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
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
{% if in0_d2 > 128 %}
    ADD LR13 LR9 CR1 ; LD.MULT R1 LR13 {{ cr.in0 }} ;;
{% endif %}
{% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 if not loop.last else 1 + 2 * (kh - end + first) }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
{% endfor %}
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
x_tap_{{b}}:
{% if pack == 1 %}
    BLT.S LR7 CR0 omit_x_{{b}} ; SET LR6 CR0 ; {{ 'ADD LR4 LR7 LR7' if in0_d2 > 128 else 'SET LR4 LR7' }} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
{% else %}
    BLT.S LR7 CR0 omit_x_{{b}} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR15 LR7 ;;
{% if pack > 4 %}
{% for n in [8, 4, 2, 1] %}
    SET LR13 CR0 ;;
    INC LR13 {{ n * pack }} ;;
    BLT.S LR15 LR13 split_skip_{{b}}_{{n}} ;;
    DEC LR15 {{ n * pack }} ; INC LR4 {{ n }} ;;
split_skip_{{b}}_{{n}}:
{% endfor %}
{% for n in [16, 8, 4, 2, 1] %}
{% if n < pack %}
    SET LR13 CR0 ;;
    INC LR13 {{ n }} ;;
    BLT.S LR15 LR13 lane_skip_{{b}}_{{n}} ;;
    DEC LR15 {{ n }} ; INC LR6 {{ n * in0_d2 }} ;;
lane_skip_{{b}}_{{n}}:
{% endif %}
{% endfor %}
{% else %}
split_{{b}}:
    BLT.S LR15 LR10 slot_{{b}} ;;
    SUB LR15 LR15 LR10 ; INC LR4 1 ; B split_{{b}} ;;
slot_{{b}}:
{% if pack > 4 %}
    SET LR6 CR0 ;;
lane_{{b}}:
{% endif %}
{% for i in range(pack-1 if pack <= 4 else 1) %}
    BEQ LR15 CR0 vertical_{{b}} ;;
    INC LR6 {{ in0_d2 }} ; DEC LR15 1 {% if pack > 4 %}; B lane_{{b}}{% endif %} ;;
{% endfor %}
vertical_{{b}}:
{% endif %}
{% endif %}
{% if padding == 0 and in0_d2 <= 128 %}
    {{ vertical(b ~ '_valid', 0, kh) }}
{% elif kh == 7 and in0_d2 > 128 %}
{% if cin == 3 %}
    BNE LR10 CR0 edge_{{b}} ; ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% else %}
    BLT.S LR2 CR0 edge_{{b}} ;;
    BGE.S LR2 {{ cr.interior_end }} edge_{{b}} ;;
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
{% if cin == 3 and kh == 7 and in0_d2 > 128 %}
    SET LR10 CR1 ; BLT.S LR2 CR0 y_edge ;;
    BGE.S LR2 {{ cr.interior_end }} y_edge ;;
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
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L output_x ;;
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H output_y ;;
    HALT ;;
{% endif %}
