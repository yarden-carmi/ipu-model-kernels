{# Copy each cache head into the two output heads that share it. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
{% for h in range(in3_d1) %}
    SET LR6 CR0 ;;
{% if h %}    INC LR6 {{ h }} ;;
{% endif %}
{% for repeat in range(2) %}
    SET LR0 LR6 ; SET LR3 CR0 ; SET LR2 LR1 ;;
    DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in3 }} ;;
copy_{{ h }}_{{ repeat }}:
    MULT.VE LR4 CR1 0 LR4 {{ cr.tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 {{ in3_d1 }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT R0 LR0 {{ cr.in3 }} ; BLT.S LR3 {{ cr.cache_end }} copy_{{ h }}_{{ repeat }} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    SET LR1 LR2 ;;
    INC LR1 1 ;;
    {# Rotate the source half-head, negating its upper half. #}
    SET LR0 CR0 ;;
    INC LR0 {{ (in0_d2 // 2 + h * out0_d3) // 128 }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR5 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR5 {{ (h * out0_d3) % 128 + out0_d3 // 2 - 1 }} ; DEC LR7 1 ; INC LR8 {{ out0_d3 // 2 - 2 }} ;;
    SET LR9 CR0 ;;
    INC LR9 {{ out0_d3 - 2 }} ;;
neg_{{ h }}_{{ repeat }}:
    MULT.EE LR5 {{ cr.neg }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.H ; INC LR5 1 ; INC LR7 1 ; BLT.S LR7 LR8 neg_{{ h }}_{{ repeat }} ;;
    SET LR5 CR0 ;;
{% if (h * out0_d3) % 128 %}    INC LR5 {{ (h * out0_d3) % 128 - 1 }} ;;
{% else %}    DEC LR5 1 ;;
{% endif %}
pos_{{ h }}_{{ repeat }}:
    MULT.EE LR5 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.H ; INC LR5 1 ; INC LR7 1 ; BLT.S LR7 LR9 pos_{{ h }}_{{ repeat }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.out0 }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.out0 }} LR4 ; SET LR0 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.out0 }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.out0 }} ; SET LR0 CR0 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 {{ h }} ;;
    LD.MULT R0 LR0 {{ cr.in2 }} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    SET LR2 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ;;
{% endfor %}
{% endfor %}
    HALT ;;
