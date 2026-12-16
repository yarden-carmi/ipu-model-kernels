    # out[r,c,0] = in3[r,c]; out[r,c,1] = in2[r,c] + in0[1+64r+2c] * in1[c]   (r < 9, c < 32)
    # in0 row R (stored 128 lanes) holds r=2R at lanes 1+2c and r=2R+1 at lanes 65+2c.
    # Gather: MULT.RC.VE with rc = 1 (even r) or 65 (odd r) times 1.0, ACC.STRIDE 64 on off keeps the
    # 32 wanted lanes at R_ACC[0..31]; stored to scratch out row 17 and reloaded (lane c -> lane c).
    # LR0 = 0, LR1 = in0 row, LR2 = r, LR3 = scratch row 17, LR4 = out row 2r, LR5 = 2r+1, LR6 = rc, LR7 = 128.
        INC LR3 17 ; INC LR5 1 ; INC LR6 1 ;;
        INC LR7 128 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for r in range(9) %}
{% if r > 0 %}
        INC LR4 2 ; INC LR5 2 ; {{ 'INC' if r % 2 else 'DEC' }} LR6 64 ;;
{% endif %}
        LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
        MULT.RC.VE LR6 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ;;
        ACTIVATE.QUANTIZE identity {{ cr.otail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
        LD.MULT.CYCLIC LR3 {{ cr.out0 }} LR0 ;;
        MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.in2 }} ;;
        MULT.VE LR7 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.otail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R1 LR2 {{ cr.in3 }} ;;
        MULT.VE LR7 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.otail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 1{% if r % 2 %} ; INC LR1 1{% endif %} ;;
{% endfor %}
        HALT ;;
