{# Copy the existing cache plane, then append its projected row. #}
    SET LR11 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR10 {{cr.planes}} ;;
    DEC LR5 1 ; DEC LR6 1 ;;
plane:
    SET LR7 {{cr.copyrows}} ; SET LR4 LR11 ;;
    LD.MULT R0 LR4 {{cr.in1}} ; DEC LR7 1 ;;
{% if in1_d2 * ((in1_d3 + 127) // 128) > 1 %}
copy:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{cr.in1_d1}} ; LD.MULT R0 LR4 {{cr.in1}} ; DEC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; BNE LR7 CR0 copy ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
    SET LR2 CR0 ; SET LR9 {{cr.chunks}} ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 {{cr.last}} ; BNE LR9 CR0 fullchunk ;;
    B prepare ;;
fullchunk:
    SET LR7 CR0 ;;
    INC LR7 127 ;;
prepare:
    DEC LR3 1 ; LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ; INC LR6 1 ; BEQ LR7 CR0 last_lane ;;
    DEC LR7 2 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ; INC LR6 1 ; BLT.S LR3 LR7 lane ;;
last_lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ;;
    BNE LR9 CR0 chunk ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
    {# Skip the padded cache rows at the end of each plane. #}
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
    INC LR11 1 ; DEC LR10 1 ; BNE LR10 CR1 plane ;;
    HALT ;;
