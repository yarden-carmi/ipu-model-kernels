{% macro group(name, ds) %}
    LD.MULT R0 LR13 {{ cr.in1 }} ; SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR6 LR13 ;;
y_{{ name }}:
    SET LR8 CR0 ; SET LR12 LR10 ;;
x_{{ name }}:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    SET LR5 LR12 ;;
channel_{{ name }}:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR4 ;;
    MULT.RC.VE LR4 LR7 0 LR4 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR5 LR5 {{ cr.in0_d3 }} ;;
    ADDBI LRD2 1 ; INC LR7 1 ; BLT.S LR7 LR11 channel_{{ name }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR12 1 ; INC LR8 1 ;;
    ADD LR6 LR6 {{ cr.blocks }} ;;
    BLT.S LR8 {{ cr.in0_d3 }} x_{{ name }} ;;
    ADDBI LRD0 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.in0_d2 }} y_{{ name }} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
group_loop:
    BEQ LR13 {{ cr.last_block }} last_group ;;
    SET LR11 CR0 ;;
    INC LR11 127 ;;
    {{ group('full', cr.valid) }}
    INC LR13 1 ; ADD LR10 LR10 {{ cr.group_stride }} ; B group_loop ;;
last_group:
    SET LR11 {{ cr.last_count }} ;;
    SUB LR11 LR11 CR1 ;;
    {{ group('last', cr.last_valid) }}
    HALT ;;
