{% if in0_d0 == 1 and in0_d1 == 2 and in0_d2 == 1 and in0_d3 == 64 and in2_d1 == 2 and in2_d2 == 1023 and out0_d1 == 4 and out0_d2 == 1024 %}
{% macro plane(channel, repeat) %}
    SET LR4 LR0 ; SET LR5 {{ cr.length }} ; LD.MULT R0 LR4 {{ cr.in2 }} ;;
copy_{{ channel }}_{{ repeat }}:
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR4 LR4 {{ cr.channels }} ; INC LR1 1 ; DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.in2 }} ; BNE LR5 CR1 copy_{{ channel }}_{{ repeat }} ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    DEC LR1 1 ;;
    {{ plane(0, 0) }}
    {{ plane(0, 1) }}
    INC LR0 1 ; INC LR6 1 ;;
    {{ plane(1, 0) }}
    {{ plane(1, 1) }}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
channel:
    SET LR3 CR0 ;;
repeat:
    SET LR4 LR0 ; SET LR5 {{ cr.height }} ; LD.MULT R0 LR4 {{ cr.in2 }} ;;
    DEC LR5 1 ;;
{% if in2_d2 > 1 %}
copy:
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR4 LR4 {{ cr.channels }} ; INC LR1 1 ; DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.in2 }} ; BNE LR5 CR1 copy ;;
{% endif %}
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR2 CR1 0 LR2 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
    BNE LR3 {{ cr.repeats }} repeat ;;
    INC LR0 1 ; INC LR6 1 ;;
    BNE LR6 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
