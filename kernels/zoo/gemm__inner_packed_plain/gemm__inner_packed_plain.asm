{# Compute a packed spatial strip, then scatter its pixel pairs into channel lanes. #}
{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set pack = 128 // in0_d3 %}
{% set stride = cr.stride_pair ~ '.L' %}
{% set n = cr.channel_pair ~ '.L' %}
{% macro tap(prefetch=true, controls='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR3 1 {% if prefetch %}; ADD LR2 LR2 {{ stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} {{ controls }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR14 {{ cr.height }} ;;
strip:
    SET LR1 CR0 ; SET LR8 CR0 ; SET LR9 LR13 ;;
    DEC LR1 1 ;;
channel:
    SET LR2 LR11 ; LD.MULT R0 LR1 {{ cr.w }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if s0_k > 32 %}
    SET LR7 CR0 ;;
    INC LR7 {{ (s0_k - 1) // 32 }} ;;
weight_block:
    LD.MULT R0 LR1 {{ cr.w }} ; INC LR1 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}
    {{ tap(true, '; DEC LR7 1 ; BNE LR7 CR1 weight_block' if loop.last else '') }}
{% endfor %}
{% endif %}
    LD.MULT R0 LR1 {{ cr.w }} ; INC LR1 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range((s0_k - 1) % 32 + 1) %}
    {{ tap(not loop.last) }}
{% endfor %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ rq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ oq }} {{ cr.strip }} LR8 ; ADD LR9 LR9 {{ stride }} ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ n }} channel ;;

    SET LR4 CR0 ; SET LR5 {{ cr.stride_pair }} ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 {{ in0_d3 }} ;;
line:
    SET LR9 CR0 ;;
pair:
    SET LR8 CR0 ; SET LR7 {{ cr.channel_pair }} ; SET LR2 {{ n }} ; LD.MULT R0 LR0 {{ cr.strip }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ oq }} ; ACC.ADD.FIRST ;;
{% if s0_n > 1 %}
    DEC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ oq }} ; ACC.RESHAPE LRD4 LRD6 6 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.strip }} ;;
{% if s0_n > 2 %}
    DEC LR2 1 ;;
gather:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ oq }} ; ACC.RESHAPE LRD4 LRD6 6 ; ADDBI LRD6 1 ; LD.MULT R0 LR8 {{ cr.strip }} ; INC LR8 1 ; DEC LR2 1 ; BNE LR2 CR1 gather ;;
{% endif %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ oq }} ; ACC.RESHAPE LRD4 LRD6 6 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ oq }} {{ cr.out0 }} LR10 {% if s0_n > 1 %}; ADDBI LRD6 1{% endif %} ;;
    INC LR10 1 ; INC LR9 2 ; ADDBI LRD4 2 ;;
    BLT.S LR9 LR3 pair ;;
    DEC LR14 1 ; BEQ LR14 CR1 batch_end ;;
    SET LR6 CR0 ; INC LR1 1 ;;
    INC LR6 {{ pack }} ;;
    BLT.S LR1 LR6 line ;;
    INC LR11 1 ; INC LR13 1 ; B strip ;;
batch_end:
{% if in0_d0 > 1 %}
    SET LR6 CR0 ; INC LR15 1 ;;
    INC LR6 {{ in0_d0 }} ;;
    BEQ LR15 LR6 done ;;
    ADD LR11 LR12 {{ cr.in_batch }} ; ADD LR13 LR13 {{ cr.res_batch_step }} ;;
    SET LR12 LR11 ; B batch ;;
done:
{% endif %}
    HALT ;;
