{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.masks ~ '.L' %}
{% macro taps(tag, count) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ; INC LR8 {{ count }} ; INC LR7 127 ;;
    LD.MULT R1 LR5 {{ cr.w }} ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; DEC LR6 1 ; DEC LR8 2 ;;
{{ tag }}_tap:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; BEQ LR6 LR8 {{ tag }}_last ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; B {{ tag }}_tap ;;
{{ tag }}_last:
    MULT.RC.VE LR0 LR7 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;; 
    SET LR10 CR0 ; DEC LR2 1 ; SUB LR9 LR9 {{ cr.pitch }} ;;
batch:
    SET LR3 CR0 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
channel:
    SET LR13 CR0 ; SET LR14 LR9 ;;
spatial:
    SET LR5 LR12 ; SET LR4 LR14 ; SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
{% if s0_k >= 128 %}
full_block:
    {{ taps('full', 128) }}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.blocks }} full_block ;;
{% endif %}
{% if s0_k % 128 %}
    {{ taps('partial', s0_k % 128) }}
{% endif %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR13 1 ; INC LR14 1 ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR13 {{ cr.pitch }} last_spatial ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B spatial ;;
last_spatial:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR3 1 ; ADD LR12 LR12 {{ cr.wstep }} ;;
    BLT.S LR3 {{ cr.s0_n }} channel ;;
    ADD LR9 LR9 {{ cr.batchstep }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.batchcount }} batch ;;
    HALT ;;
