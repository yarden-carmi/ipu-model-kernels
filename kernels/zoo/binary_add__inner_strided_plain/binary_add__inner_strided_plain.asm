{% macro gather_one(i) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.byte_step }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR12 1 ;;
    INC LR5 {{ out0_d1 // 128 }} ; INC LR4 {{ out0_d1 % 128 }} ;;
    BLT.S LR4 LR13 nowrap{{ i }} ;;
    DEC LR4 128 ; INC LR5 1 ;;
nowrap{{ i }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR15 CR0 ; INC LR13 128 ;;
outer:
    SET LR14 LR6 ; SET LR10 CR0 ;;
chunk:
    SET LR5 LR14 ; SET LR4 LR7 ; SET LR3 {{ cr.neg_byte_step }} ;;
    SET LR12 CR0 ;;
gather:
    {{ gather_one(0) }}
    {{ gather_one(1) }}
    BLT.S LR12 LR13 gather ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; INC LR9 1 ;;
    ADD LR14 LR14 {{ cr.stride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} chunk ;;
    INC LR7 1 ; INC LR15 1 ;;
    BLT.S LR7 LR13 base_ok ;;
    SET LR7 CR0 ; INC LR6 1 ;;
base_ok:
    BLT.S LR15 {{ cr.rows }} outer ;;
{% if out0_d1 % 256 %}
    SET LR9 CR0 ;;
padding:
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.pad_rows }} padding ;;
{% endif %}
    HALT ;;
