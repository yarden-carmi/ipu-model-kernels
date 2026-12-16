{#- out0[h, j] = in0[64 h + 2 j] * in1[j], h = 0..8, j = 0..31.
    Per head h (unrolled): load in0 row h // 2 into the cyclic window; gather its even columns of the window shifted by
    64 (h odd) or 0 (h even) into R_ACC lanes 0..31 (ACC.STRIDE 64 on on); store that row into out0 row h (scratch);
    reload it into the cyclic window at 128; multiply by in1 (R0) and store out0 row h. -#}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    SET LR14 CR0 ;;
{% for h in range(out0_d1) %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 {{ h // 2 }} ; INC LR2 {{ (h % 2) * 64 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on on LR0 ;;
    SET LR6 CR0 ;;
    INC LR6 {{ h }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.out0 }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% endfor %}
    HALT ;;
