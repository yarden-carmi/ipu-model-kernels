{% macro compute(ds) %}
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_hi_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.fp_lo_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_hi }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 {{ cr.nx_lo }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
token:
    SET LR4 CR0 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR4 1 ;;
    BEQ LR4 LR6 last ;;
    {{ compute(cr.ds_pair ~ '.H') }}
    B chunk ;;
last:
    {{ compute(cr.ds_pair ~ '.L') }}
    INC LR3 1 ; ADD LR2 LR2 {{ cr.skip }} ;;
    BLT.S LR3 {{ cr.tokens }} token ;;
    HALT ;;
