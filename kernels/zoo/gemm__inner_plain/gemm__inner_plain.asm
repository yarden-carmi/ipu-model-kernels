{% set chunks = (s0_k + 127) // 128 %}
{% set last = (s0_k - 1) % 128 + 1 %}
{% set full = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{# R1 keeps the final activation chunk live across every output tile. #}
{% macro chunk(tag, count, more) %}
{% if more %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 LR12 ; DEC LR9 1 ;;
{% elif count > 1 %}
    SET LR3 LR7 ;;
{% endif %}
{% if count > 1 %}
{{ tag }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; {{ weight() }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR13' if more else 'LR14' }} {{ tag }} ;;
{% endif %}
    MULT.RC.VE LR0 {{ 'LR3' if count > 1 else 'LR15' }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if count > 1 %} ; INC LR3 1{% endif %}{% if more %} ; {{ weight() }} ; BNE LR9 CR0 full_chunk{% else %} ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.s0_m }} ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    DEC LR12 1 ; INC LR13 125 ; INC LR14 {{ last + 125 }} ;;
    INC LR7 127 ; INC LR15 128 ; DEC LR5 1 ;;
    SET LR11 {{ cr.chunks }} ; DEC LR8 1 ;;
    DEC LR11 1 ;;
row:
    SET LR4 LR12 ; SET LR6 {{ cr.tiles }} ; LD.MULT R1 LR11 {{ cr.in0 }} ;;
tile:
    {{ weight() }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; {{ weight() }} ; DEC LR9 1 ;;
{% if chunks > 1 %}
full_chunk:
    {{ chunk('full_lane', 128, true) }}
{% endif %}
    {{ chunk('last_lane', last, false) }}
{% if s0_n % 128 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; DEC LR6 1 ; BEQ LR6 CR1 tail ;;
    {{ store(cr.full) }} ; B tile ;;
tail:
    {{ store(cr.tail) }} ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; DEC LR6 1 ; {{ store(cr.full) }} ; BNE LR6 CR1 tile ;;
{% endif %}
    SET LR8 LR11 ; ADD LR11 LR11 {{ cr.chunks }} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
