{# Traverse the merge view in storage order, skipping padded K lanes. #}
{% set aligned = in0_d3 >= 3 and s0_k % in0_d3 == 0 and s0_k // in0_d3 <= 32 %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {{ extra }} ;;
{% endmacro %}
{% macro stream(label) %}
    {{ mac('; INC LR3 1 ; LD.MULT.CYCLIC LR4 ' ~ cr.w ~ ' LR0 ; INC LR4 1 ; BLT.S LR3 LR7 ' ~ label) }}
{% endmacro %}
{% macro store(ds, extra) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR10 {{ cr.output_rows }} ; SET LR12 {{ cr.input_width }} ;;
    DEC LR5 1 ; DEC LR12 1 ; DEC LR11 1 ;;
{% if aligned %}
    SET LR7 LR12 ; DEC LR8 1 ;;
    DEC LR7 2 ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR2 LR8 ; SET LR3 LR11 ;;
{% if aligned %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% for i in range(s0_k // in0_d3) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR3 LR11 ;;
lane_{{ i }}:
    {{ stream('lane_' ~ i) }}
{% if not loop.last %}
    {{ mac('; INC LR3 1 ; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR2 1') }}
{% else %}
    {{ mac('; INC LR3 1 ; LD.MULT R0 LR5 ' ~ cr.in1 ~ ' ; INC LR5 1 ; DEC LR6 1') }}
{% endif %}
{% endfor %}
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR9 {{ cr.s0_k }} ;;
chunk:
    SUB LR13 LR12 LR3 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    BLT.S LR9 LR13 partial ;;
    SET LR7 LR12 ; B prepare ;;
partial:
    SET LR13 LR9 ; ADD LR7 LR3 LR9 ;;
prepare:
    SUB LR9 LR9 LR13 ; DEC LR7 2 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    BLT.S LR7 LR3 last_lane ;;
lane:
    {{ stream('lane') }}
last_lane:
    {{ mac('; INC LR3 1') }}
    BNE LR3 LR12 finish_k ;;
    INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; BNE LR9 CR0 chunk ;;
finish_k:
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; DEC LR6 1 ;;
{% endif %}
{% if s0_n % 128 == 0 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; BNE LR6 CR0 tile ;;
    SET LR8 LR2 {% if not aligned %}; SET LR11 LR3 {% endif %} ; DEC LR10 1 ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full, '; B tile') }}
last_tile:
    {{ store(cr.tail, '; SET LR8 LR2' if aligned else '; SET LR8 LR2 ; SET LR11 LR3') }}
    DEC LR10 1 ;;
{% endif %}
    BNE LR10 CR0 row ;;
    HALT ;;
