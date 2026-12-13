    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{cr.tiles}} ; SET LR10 CR0 ; DEC LR4 1 ;;
    DEC LR5 1 ;;
tile:
    SET LR2 CR0 ; SET LR9 {{cr.chunks}} ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
    INC LR7 127 ; BNE LR9 CR0 lane_setup ;;
    SET LR7 {{cr.end}} ;;
lane_setup:
    DEC LR3 1 ; DEC LR7 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; BLT.S LR7 CR0 last ;;
    DEC LR7 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; BLT.S LR3 LR7 lane ;;
last:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{cr.in1}} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; INC LR10 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% set pad = ((out0_d2 * 256 + 127) // 128) - ((s0_n + 127) // 128) %}
{% if pad > 0 %}
    SET LR6 CR0 ;;
{% for bit in range(pad.bit_length()-1, -1, -1) %}
{% if not loop.first %}    ADD LR6 LR6 LR6 ;;{% endif %}
{% if (pad // (2 ** bit)) % 2 %}    INC LR6 1 ;;{% endif %}
{% endfor %}
zero_padding:
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR1 zero_padding ;;
{% endif %}
    HALT ;;
