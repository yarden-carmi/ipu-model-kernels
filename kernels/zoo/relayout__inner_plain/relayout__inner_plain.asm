{% if in0_d3 == 64 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    INC LR5 2 ;;
row:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off on LR0 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off on LR5 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.channels}} row ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    HALT ;;
{% elif in0_d3 % 128 == 0 and in0_d2 % 2 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
plane_copy:
    SET LR4 CR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.plane_rows}} copy ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    SET LR4 CR0 ;;
zero:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.zero_rows}} zero ;;
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} plane_copy ;;
    HALT ;;
{% elif in0_d3 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
row:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{cr.fullcount}} row ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
plane:
    SET LR8 CR0 ;;
pair:
    SET LR5 CR0 ; SET LR7 CR0 ;;
pixel:
    SET LR6 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1 ; SET LR3 CR0 ;;
lane:
    MULT.EE LR3 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR3 1 ; INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR5 128 notfull ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
notfull:
    BLT.S LR6 {{cr.width}} checkchunk ;;
    INC LR8 1 ; INC LR7 1 ;;
    BLT.S LR8 {{cr.pixels}} checkpair ;;
    B finishpair ;;
checkpair:
    BLT.S LR7 2 pixel ;;
finishpair:
    BEQ LR5 CR0 pairdone ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
pairdone:
    BLT.S LR8 {{cr.pixels}} pair ;;
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} plane ;;
    HALT ;;
checkchunk:
    BLT.S LR3 128 lane ;;
    B chunk ;;
{% endif %}
