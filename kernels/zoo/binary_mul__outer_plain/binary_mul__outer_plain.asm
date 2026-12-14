{# Stage 1: y[p] = x[p] * scale + bias for each pixel row p (lanes = channel), stored to the scratch y.
   Scale is split as high (a power of two, exact) + rest, as in the accepted affine kernels. #}
{% set dsh = cr.ds_pair ~ '.H' %}
{% set dsl = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set qy = cr.qf_y ~ '.L' %}
    SET LR0 CR0 ;;
    SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.c0 }} LR0 ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.c2 }} LR1 ;;
    SET LR2 CR0 ;;
    INC LR2 128 ;;
    INC LR2 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
pix:
    MULT.RC.VV LR0 R0 0 LR0 {{ dsh }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ dsh }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ dsh }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ dsl }} {{ qy }} {{ cr.y }} LR3 ;;
    INC LR3 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR3 {{ cr.pr }}.L pix ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ dsh }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ dsh }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ dsh }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ dsl }} {{ qy }} {{ cr.y }} LR3 ;;

{# Stage 2: out0 element e = ((n*H + h)*C + c)*W + w (rows of 128 in order) takes y[(n*H + h)*W + w] lane c.
   LR6 = w, LR7 = c, LR8 = (n*H + h)*W, LR5 = output row, LR4 = lane of the row. #}
    SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    SET LR5 CR0 ;;
row:
    SET LR4 CR0 ;;
elem:
    ADD LR9 LR8 LR6 ;;
    LD.MULT R0 LR9 {{ cr.y }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ dsh }} {{ qy }} ; AGG.SUM.FIRST LR4 {{ dsh }} ;;
    INC LR4 1 ; INC LR6 1 ;;
    BNE LR6 {{ cr.wc }}.L chk ;;
    SET LR6 CR0 ; INC LR7 1 ;;
    BNE LR7 {{ cr.wc }}.H chk ;;
    SET LR7 CR0 ; ADD LR8 LR8 {{ cr.wc }}.L ;;
chk:
    BNE LR4 {{ cr.lanes }}.L elem ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ dsl }} {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    BNE LR5 {{ cr.pr }}.H row ;;
    HALT ;;
