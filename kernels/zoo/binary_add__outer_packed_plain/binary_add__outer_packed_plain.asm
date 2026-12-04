{% set pixels = out0_d0 * out0_d2 * out0_d3 %}
{% set pairs = pixels // 2 %}
    SET LR0 {{ cr.minus_one }} ; SET LR1 CR0 ; SET LR2 {{ cr.minus_one }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR3 2 ;;
{% if pairs > 0 %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR0 1 ;;
{% if pairs > 1 %}
pair:
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR4 ; LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR0 1 ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR0 1 ; INC LR1 1 ; INC LR2 1 ; {% if pairs > 2 %}BLT.S LR1 {{ cr.pair_limit }} pair ;{% endif %} ;;
{% endif %}
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR4 ; LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR0 1 ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endif %}
{% if pixels % 2 %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; INC LR0 1 ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    HALT ;;
