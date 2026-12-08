{% set chunks = (out0_d1 * out0_d3 + 127) // 128 %}
{% if chunks == 2 and out0_d2 >= 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR5 {{ cr.coefficient }} 0 LR5 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    MULT.VE LR5 {{ cr.coefficient }} 0 LR5 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 {{ in0_d0 * ((in0_d2 + 127) // 128) - 1 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% if out0_d2 > 2 %}
position:
    MULT.VE LR5 {{ cr.coefficient }} 0 LR5 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    MULT.VE LR5 {{ cr.coefficient }} 0 LR5 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 {{ in0_d0 * ((in0_d2 + 127) // 128) - 1 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 LR14 position ;;
{% endif %}
    MULT.VE LR5 {{ cr.coefficient }} 0 LR5 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    MULT.VE LR5 {{ cr.coefficient }} 0 LR5 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 {{ (in0_d2 + 127) // 128 }} ; INC LR0 1 ; BLT.S LR0 LR13 batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR5 CR0 ;;
position:
{% for i in range(chunks) %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR5 {{ cr.coefficient }} 0 LR5 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if i == chunks - 1 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR3 {{ in0_d0 * ((in0_d2 + 127) // 128) - chunks }} ; INC LR4 1 ; BLT.S LR4 LR15 position ;;
    INC LR2 {{ (in0_d2 + 127) // 128 }} ; INC LR0 1 ; BLT.S LR0 LR13 batch ;;
    HALT ;;
{% endif %}
