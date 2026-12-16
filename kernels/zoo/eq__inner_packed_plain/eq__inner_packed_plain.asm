{% macro item(rc) %}
    LD.MULT R0 LR3 {{cr.in1}} ;;
    MULT.RC.VE {{rc}} {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR2 ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE {{rc}} {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
    LD.MULT R0 LR0 {{cr.one}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
    ACTIVATE.QUANTIZE relu {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
    ACTIVATE.QUANTIZE relu {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
    ACTIVATE.QUANTIZE relu {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ;;
    ACTIVATE.QUANTIZE relu {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
    INC LR8 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR6 128 ; SET LR8 CR0 ;;
    INC LR7 {{ in0_d3 }} ;;
group:
    LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 ;;
    INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.in0}} LR6 ;;
    INC LR4 1 ;;
    {{ item("LR0") }}
    {{ item("LR7") }}
    INC LR5 1 ;;
    BLT.S LR5 {{cr.groups}} group ;;
    HALT ;;
