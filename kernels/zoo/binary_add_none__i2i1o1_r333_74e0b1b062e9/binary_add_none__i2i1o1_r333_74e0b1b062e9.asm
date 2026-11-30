{% macro body(T, S) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR7 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR0 {{ T }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ T }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ T }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR5 LR7 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.last0 }} c{{ S }} ;;
    SET LR7 {{ cr.last0 }} ;;
c{{ S }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR8 CR0 ; INC LR2 128 ;;
ploop:
    SET LR5 LR3 ; SET LR7 LR3 ; SET LR6 {{ cr.blocks }} ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.last0 }} pc1 ;;
    SET LR7 {{ cr.last0 }} ;;
pc1:
    BEQ LR6 CR0 lastblk ;;
fullloop:
{{ body(cr.tailF, 'F') }}
    DEC LR6 1 ;;
    BNE LR6 CR0 fullloop ;;
lastblk:
{{ body(cr.tailL, 'L') }}
    ADD LR3 LR3 {{ cr.d1div }} ; ADD LR4 LR4 {{ cr.d1mod }} ;;
    BLT.S LR4 LR2 pc2 ;;
    SUB LR4 LR4 LR2 ; INC LR3 1 ;;
pc2:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.pcount }} ploop ;;
    HALT ;;
