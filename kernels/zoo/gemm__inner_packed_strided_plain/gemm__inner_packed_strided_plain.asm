{# Keep the original output-lane broadcast MAC, walking packed input groups. #}
{% set fast = in0_d3 == 64 and in0_d2 % 2 == 0 and k % 128 == 0 %}
{% set act = act_out0 | default('identity') %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }}
{%- endmacro %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
{% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1
{%- endmacro %}
{% macro chunk(label) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ; INC LR2 1 ;;
{{ label }}:
    {{ mac() }} ; INC LR3 1 ; BLT.S LR3 LR9 {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR12 {{ cr.groups }} ;;
    DEC LR5 1 ;;
{% if fast %}
    SET LR9 {{ cr.lane_count }} ;;
    DEC LR9 2 ;;
{% endif %}
{% if in1_d2 // 128 > 32 %}
    {{ number('LR6', in1_d2 // 128) }}
{% endif %}
row:
{% macro prefix_row(countdown=false) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1{% if countdown %} ; DEC LR13 1{% endif %} ;;
    {{ store('L') }}{% if countdown %} ; BNE LR13 CR0 prefix{% endif %} ;;
{% endmacro %}
{% if in1_d2 // 128 <= 32 %}
{% for p in range(in1_d2 // 128) %}
    {{ prefix_row() }}
{% endfor %}
{% else %}
    SET LR13 LR6 ;;
prefix:
    {{ prefix_row(true) }}
{% endif %}
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight() }} ;;
{% if in1_d2 % 128 %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; SET LR2 LR8 ; B dot ;;
{% endif %}
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ;;
dot:
{% if fast %}
{% if k // 128 <= 32 %}
{% for c in range(k // 128) %}
    {{ chunk('lane_' ~ c) }}
{% endfor %}
{% else %}
    {{ number('LR13', k // 128) }}
chunks:
    {{ chunk('lane') }}
    DEC LR13 1 ; BNE LR13 CR1 chunks ;;
{% endif %}
{% else %}
    SET LR14 LR11 ; SET LR9 LR12 ; SET LR13 {{ cr.k }} ;;
reload:
    SET LR15 LR2 ; SET LR3 LR14 ;;
    BLT.S LR14 {{ cr.lane_count }} load ;;
    INC LR15 1 ; SUB LR3 LR3 {{ cr.lane_count }} ;;
load:
    LD.MULT R0 LR15 {{ cr.in0 }} ; DEC LR3 1 ;;
scalar:
    {{ mac() }} ; INC LR3 1 ; INC LR14 1 ;;
    DEC LR13 1 ; BEQ LR9 CR1 short_group ;;
    BEQ LR14 {{ cr.group_width }} wrap ;;
    B check_end ;;
short_group:
    BNE LR14 {{ cr.last_width }} check_end ;;
wrap:
    SET LR14 CR0 ; ADD LR2 LR2 LR7 ; DEC LR9 1 ; BNE LR9 CR1 wrap_done ;;
    SET LR9 {{ cr.groups }} ;;
wrap_done:
    BEQ LR13 CR0 dot_done ;;
    B reload ;;
check_end:
    BEQ LR13 CR0 dot_done ;;
    BEQ LR14 {{ cr.lane_count }} reload ;;
    B scalar ;;
{% endif %}
dot_done:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store('L') }} ; B tile ;;
last_tile:
    {{ store('H') }} ; SET LR8 LR2 ;;
{% if not fast %}
    SET LR11 LR14 ; SET LR12 LR9 ;;
{% endif %}
{% if in1_d2 // 128 > 32 %}
    {{ number('LR6', in1_d2 // 128) }}
{% endif %}
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
