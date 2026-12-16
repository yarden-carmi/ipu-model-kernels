{#- out0[j, k, 0] = in3[j, k];  out0[j, k, 1] = in2[j, k] + in0v[j, k] * in1[k]
    in0v[j, k] = in0[1 + 64 j + 2 k] (the heads view). Per row j (unrolled):
    gather in0v into R_ACC by ACC.STRIDE 64 odd columns from in0 row j // 2 (window at lane 64 for odd j),
    store it into out row 9 + j (lanes 0..31), reload it into R_CYCLIC slot 128, multiply by in1 (R0),
    add in2 (x1), store. Row out0 (d4 = e, d1 = j) is row e * out0_d1 + j. -#}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
{% for j in range(out0_d1) %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 {{ j // 2 }} ; INC LR2 {{ (j % 2) * 64 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on_inv off LR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 {{ out0_d1 + j }} ; INC LR7 {{ j }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds32 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.out0 }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR7 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds32 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    SET LR8 CR0 ;;
    INC LR8 {{ j }} ;;
    LD.MULT R0 LR8 {{ cr.in3 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds32 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% endfor %}
    HALT ;;
