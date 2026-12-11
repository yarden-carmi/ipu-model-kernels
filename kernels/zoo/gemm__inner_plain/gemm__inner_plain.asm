{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set partial = s0_k % 128 %}
{% macro load_weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {{ extra }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
row:
    ADD LR9 LR8 LR14 ; SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    {{ load_weight() }} ; SET LR2 LR8 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; {{ load_weight() }} ;;
{% if s0_k >= 128 %}
{% if partial %}
    DEC LR9 1 ;;
{% endif %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR15 ;;
lane:
    {{ mac('; ' ~ load_weight() ~ ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.lane_end ~ ' lane') }}
    INC LR2 1 ; INC LR3 1 ;;
{% if partial %}
    {{ mac('; ' ~ load_weight() ~ ' ; BLT.S LR2 LR9 chunk') }}
    INC LR9 1 ;;
{% else %}
    BLT.S LR2 LR9 more_chunks ;;
    {{ mac() }}
    B adds ;;
more_chunks:
    {{ mac('; ' ~ load_weight() ~ ' ; B chunk') }}
{% endif %}
{% endif %}
{% if partial %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR15 ;;
{% if partial > 1 %}
    SET LR7 CR0 ;;
{% if partial > 2 %}
    INC LR7 {{ partial - 2 }} ;;
{% endif %}
    DEC LR7 1 ;;
tail_lane:
    {{ mac('; ' ~ load_weight() ~ ' ; INC LR3 1 ; BLT.S LR3 LR7 tail_lane') }}
{% endif %}
    {{ mac('; INC LR3 1') }}
{% endif %}
adds:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.c }} ; SET LR11 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_c }}.L ; ACC.ADD ; DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }} ; INC LR5 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; INC LR5 1 ; SET LR8 LR9 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
