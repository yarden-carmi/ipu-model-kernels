    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
feature:
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR3 1 ;;
element:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR3 1 ; INC LR5 1 ; INC LR8 1 ;;
    BLT.S LR8 LR15 no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
    INC LR2 1 ;;
no_store:
    BLT.S LR5 LR14 not_end ;;
    INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 LR13 feature ;;
{% if (in0_d1 * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endif %}
{% if ((in0_d1 + 1023) // 1024 * 1024 * in0_d2 + 127) // 128 > (in0_d1 * in0_d2 + 127) // 128 %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
zero_pad:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR7 1 ;;
    BLT.S LR7 {{cr.skip}} zero_pad ;;
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR12 batch ;;
    HALT ;;
not_end:
    BLT.S LR3 LR15 element ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR3 1 ;;
    BLT.S LR0 CR1 element ;;
