{% set pixels = out0_d0 * out0_d2 * out0_d3 %}
{% set pairs = pixels // 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 2 ;;
{% if pairs %}
pair:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR3 ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR1 {{ cr.pixels }} next_pair ;;
    B pairs_done ;;
next_pair:
    INC LR2 1 ; B pair ;;
pairs_done:
{% if pixels % 2 %}
    INC LR2 1 ;;
{% endif %}
{% endif %}
{% if pixels % 2 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
    HALT ;;
