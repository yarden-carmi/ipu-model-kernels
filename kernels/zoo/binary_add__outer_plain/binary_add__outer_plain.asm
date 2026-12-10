    {% set chunks = (in0_d2 + 127) // 128 %}
    {% macro chunk(b) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds if (b == chunks - 1 and in0_d2 % 128 != 0) else cr.fullds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR1 1 ; INC LR3 1 ; INC LR4 1 ;;
    {% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR2 128 ;;
n_loop:
    SET LR6 CR0 ;;
c_loop:
    SET LR5 CR0 ; SET LR3 CR0 ;;
w_loop:
{% for b in range(chunks) %}
    {{ chunk(b) }}
{% endfor %}
    ADD LR1 LR1 {{ cr.in_wstep }} ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.w_count }} w_loop ;;
    SUB LR1 LR1 {{ cr.in_ccorr }} ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.c_count }} c_loop ;;
    ADD LR1 LR1 {{ cr.in_nstep }} ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.n_count }} n_loop ;;
    HALT ;;
