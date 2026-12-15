{% macro gather(g, count) %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    ADDB LRD8 LR0 ; ADDBI LRD10 {{ (g * 21) % 256 }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR4 ; INC LR12 {{ g }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR4 ; INC LR13 {{ count - 1 }} ;;
gather_{{ g }}:
    MULT.RC.VE LR4 LR0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADDBI LRD8 {{ in0_d1 % 256 }} ; ADDBI LRD10 1 ; DEC LR13 1 ; BGT.S LR13 CR0 gather_{{ g }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; DEC LR1 1 ;;
channel:
    SET LR3 CR0 ; SET LR2 LR6 ; INC LR6 1 ;;
    LD.MULT R0 LR2 {{ cr.in2_base }} ;;
row:
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in2_base }} ; ADD LR2 LR2 {{ cr.stride }} ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 LR14 row ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% for g in range((in0_d3 + 20) // 21) %}
    {{ gather(g, [21, in0_d3 - g * 21] | min) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    INC LR0 1 ; BLT.S LR0 {{ cr.lastchannel }} channel ;;
    HALT ;;
