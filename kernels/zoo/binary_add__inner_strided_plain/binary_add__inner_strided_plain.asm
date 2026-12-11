{% if in0_d2 * ((in0_d3 + 127) // 128) == 1 and in2_d2 * ((in2_d3 + 127) // 128) > 1 %}
    SET LR5 {{ cr.groups }} ; DEC LR7 1 ; SET LR3 {{ cr.copyrows }} ;;
outer_fast:
    SET LR6 LR8 ; INC LR8 1 ; LD.MULT R0 LR6 {{ cr.in2 }} ; DEC LR3 1 ;;
copy_fast:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in2 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR6 2 ; DEC LR3 1 ; BNE LR3 CR1 copy_fast ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; DEC LR5 1 ; SET LR3 {{ cr.copyrows }} ; BNE LR5 CR1 outer_fast ;;
    HALT ;;
{% else %}
    INC LR2 128 ; SET LR5 {{ cr.groups }} ;;
outer:
    SET LR3 {{ cr.copyrows }} ; SET LR6 LR8 ; INC LR8 1 ;;
    LD.MULT R0 LR6 {{ cr.in2 }} ; DEC LR3 1 ; SET LR7 LR4 ;;
    DEC LR7 1 ;;
{% if in2_d2 * ((in2_d3 + 127) // 128) > 1 %}
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in2 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR6 2 ; DEC LR3 1 ; BNE LR3 CR1 copy ;;
    ADD LR4 LR7 CR1 ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; SET LR7 LR4 ; INC LR4 1 ;;
{% if in0_d2 * ((in0_d3 + 127) // 128) == 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ; SET LR7 LR4 ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; DEC LR5 1 ; BNE LR5 CR1 outer ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    SET LR3 {{ cr.addrows }} ;;
add:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ; SET LR7 LR4 ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; DEC LR3 1 ; BNE LR3 CR1 add ;;
    DEC LR5 1 ; BNE LR5 CR1 outer ;;
{% endif %}
    HALT ;;
{% endif %}
