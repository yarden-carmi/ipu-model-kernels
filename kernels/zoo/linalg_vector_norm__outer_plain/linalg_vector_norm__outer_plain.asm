    SET LR0 CR0 ; LD.LUT 0 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{cr.lut_rsqrt}} LR0 ;;
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR7 4 ;;
slot:
    SET LR2 LR8 ; SET LR9 CR0 ;;
    INC LR9 {{in0_d2}} ;;
pixel:
    SET LR3 LR2 ; SET LR4 {{cr.chunks}} ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.full}}.L ; INC LR3 1 ; DEC LR4 1 {% if in0_d1 > 128 %}; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0{% endif %} ;;
{% if in0_d1 > 128 %}
{% if in0_d1 > 256 %}
chunk:
    MULT.RC.VS LR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ; DEC LR4 1 ; BNE LR4 CR1 chunk ;;
{% endif %}
    MULT.RC.VS LR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ;;
{% endif %}
    SET LR1 CR0 ; ACTIVATE.QUANTIZE identity {{cr.one}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR1 ;;
    INC LR1 1 ; ACTIVATE.QUANTIZE rsqrt {{cr.one}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR1 ;;
    SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    SET LR1 LR10 ;;
    INC LR1 2 ;;
    ACTIVATE.QUANTIZE identity {{cr.one}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR1 ;;
    ADD LR2 LR2 {{cr.ystep}} ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 pixel ;;
    ADD LR8 LR8 {{cr.chunks}} ; DEC LR7 1 ; BNE LR7 CR1 slot ;;
    SET LR6 CR0 ; SET LR1 CR0 ;;
    DEC LR6 1 ; INC LR1 2 ;;
gather:
    LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.one}}.L {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{cr.pixels}} gather ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{cr.groups}} group ;;
    HALT ;;
