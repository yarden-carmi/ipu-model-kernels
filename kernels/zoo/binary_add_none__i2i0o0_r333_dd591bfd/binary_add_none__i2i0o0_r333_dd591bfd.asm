{% macro gather() %}
    MULT.VE LR12 CR1 0 LR12 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 4 ;;
    ADDBI LRD2 4 ;;
{% endmacro %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
row:
    SET LR9 CR0 ; SET LR11 LR7 ;;
block:
    SET LR0 CR0 ; SET LR1 {{ cr.sequence }} ; SET LR2 CR0 ;;
    SET LR3 {{ cr.sequence }} ;;
    MULT.EE LR12 CR0 0 LR12 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR11 ; ADDB LRD0 LR6 ;;
{% for c in range(8) %}
{% if in0_d1 % 32 == 16 and c % 2 == 1 and in0_d1 > 16 %}
    SET LR5 LR4 ; BLT.S LR6 {{ cr.half }} low_{{ c }} ;;
    INC LR5 1 ; ADDBI LRD0 -64 ; B load_{{ c }} ;;
low_{{ c }}:
    ADDBI LRD0 64 ;;
load_{{ c }}:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% else %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% if in0_d1 % 32 == 16 and c % 2 == 1 %}    ADDBI LRD0 64 ;;
{% endif %}
{% endif %}
    {{ gather() }}
{% if in0_d1 % 32 == 16 and c % 2 == 1 and in0_d1 > 16 %}
    SET LR0 CR0 ; SET LR1 {{ cr.sequence }} ;;
    ADDB LRD0 LR6 ;;
{% elif in0_d1 % 32 == 16 and c % 2 == 1 %}    ADDBI LRD0 -64 ;;
{% endif %}
{% if in0_d1 % 32 == 0 %}
    INC LR4 {{ in0_d1 // 32 }} ;;
{% elif c % 2 == 1 %}
    INC LR4 {{ in0_d1 // 16 }} ;;
{% else %}
    INC LR4 {{ in0_d1 // 32 }} ;;
{% endif %}
{% endfor %}
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR12 CR1 0 LR12 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR9 1 ;;
    INC LR11 {{ in0_d1 // 4 }} ; BLT.S LR9 {{ cr.blocks }} block ;;
    INC LR8 1 ; INC LR6 4 ;;
    BLT.S LR8 {{ cr.out0_d1 }} next_row ;;
    HALT ;;
next_row:
    BLT.S LR6 {{ cr.lanes }} row ;;
    SET LR6 CR0 ; INC LR7 1 ; B row ;;
