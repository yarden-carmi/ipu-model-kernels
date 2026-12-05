{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    DEC LR3 1 ; DEC LR9 1 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
    DEC LR11 1 ; SET LR12 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
clsb:
    SET LR2 LR5 ;;
    LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR4 1 ; ADD LR5 LR5 {{cr.kp1}} ; BLT.S LR4 {{cr.blocks_m1}} clsb ;;
patch:
    SET LR4 CR0 ; SET LR5 CR0 ;;
blk:
    SET LR2 LR5 ; SET LR6 CR0 ;;
    INC LR2 1 ; SET LR15 CR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ;;
ci:
    ADD LR7 LR9 LR15 ;;
    ADD LR15 LR15 {{cr.cstep}} ;;
{% for ky in range(kh) %}
    LD.MULT R0 LR7 {{cr.in0}} ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{cr.in0}} ; INC LR7 1 ; SET LR1 LR11 ;;
{% for kx in range(kw) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ; INC LR1 1 ; INC LR2 1{% if ky == kh - 1 and kx == kw - 1 %} ; INC LR6 1 ; BLT.S LR6 {{cr.cin_m1}} ci{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR4 1 ; ADD LR5 LR5 {{cr.kp1}} ; BLT.S LR4 {{cr.blocks_m1}} blk ;;
    INC LR10 1 ; INC LR11 16 ; BLT.S LR10 {{cr.pw_m1}} patch ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ; INC LR9 32 ;;
    INC LR12 1 ; BLT.S LR12 {{cr.ph_m1}} patch ;;
    HALT ;;
