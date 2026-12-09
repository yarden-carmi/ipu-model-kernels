{# Channel vectors are already in lanes. Walk columns first to produce the
   requested column-major output, and gather the four input pixels in place. #}
{% set chunks = (in0_d1 + 127) // 128 %}
{% if chunks == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
column:
    SET LR2 LR1 ; SET LR10 CR0 ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR4 LR2 CR1 ; ADD LR5 LR2 {{ cr.rowstep }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR6 LR5 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR2 LR2 {{ cr.tworows }} ; INC LR10 1 ;;
    INC LR9 1 ; BLT.S LR10 {{ cr.outheight }} row ;;
    ADD LR1 LR1 {{ cr.twocols }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.outwidth }} column ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
column:
    SET LR2 LR1 ; SET LR10 CR0 ;;
row:
    SET LR3 LR2 ; SET LR11 CR0 ;;
chunk:
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR4 LR3 {{ cr.chunks }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR5 LR3 {{ cr.rowstep }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR6 LR5 {{ cr.chunks }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    INC LR11 1 ;;
{% if chunks > 1 and in0_d1 % 128 %}
    BLT.S LR11 {{ cr.chunks }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    BEQ CR0 CR0 stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
stored:
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% endif %}
    INC LR3 1 ; INC LR9 1 ; BLT.S LR11 {{ cr.chunks }} chunk ;;
    ADD LR2 LR2 {{ cr.tworows }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.outheight }} row ;;
    ADD LR1 LR1 {{ cr.twocols }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.outwidth }} column ;;
    HALT ;;
{% endif %}
