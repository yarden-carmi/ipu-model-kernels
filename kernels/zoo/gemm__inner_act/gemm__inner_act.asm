{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for i in range(0,value,255) %} INC {{reg}} {{[255,value-i]|min}} ;; {% endfor %}
{% endmacro %}
{% macro bias(first=false) %}
    LD.MULT R0 LR7 {{cr.coeff}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR7 1 ;;
{% endmacro %}
{% macro product() %}
    LD.MULT R0 LR7 {{cr.coeff}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    {{number('LR15', in0_d0)}}
batch:
    SET LR14 CR0 ;
    {{number('LR12', n)}}
channel:
    SET LR4 CR0 ; SET LR5 LR13 ; SET LR11 {{cr.channel_stride}} ;;
stage:
    SET LR7 LR14 ; SET LR6 LR5 ;;
    {{bias(true)}}
    {{bias()}}
    {{bias()}}
    {{number('LR8', k)}}
dot:
    LD.MULT.CYCLIC LR6 {{cr.in0}} LR0 ;;
    ADD LR6 LR6 {{cr.channel_stride}} ;;
    {{product()}}
    {{product()}}
    {{product()}}
    DEC LR8 1 ;;
    BNE LR8 CR0 dot ;;
    ACTIVATE.QUANTIZE identity {{cr.full_pair}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR4 ;;
    LD.MULT R0 LR4 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_pair}}.L {{cr.qf_in0}}.L ; ACC.SUB ; ADD LR6 LR4 {{cr.channel_stride}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full_pair}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR6 ;;
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_pair}}.L {{cr.qf_in0}}.L ; ACC.SUB ; ADD LR6 LR6 {{cr.channel_stride}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full_pair}}.L {{cr.qf_in0}}.L {{cr.tmp}} LR6 ;;
    INC LR4 1 ; INC LR5 1 ; DEC LR11 1 ;;
    BNE LR11 CR0 stage ;;
    SET LR14 LR7 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
group:
    SET LR3 CR0 ; SET LR5 LR10 ; SET LR11 {{cr.out_rows}} ;;
outrow:
    BGE.S LR2 {{cr.width}} zero_row ;;
    SET LR4 CR0 ; SET LR6 {{cr.full_pair}}.H ;;
    BNE LR11 CR1 lanes ;;
    SET LR6 {{cr.tail_pair}}.H ;;
lanes:
    BGE.S LR2 {{cr.width}} padding ;;
    LD.MULT R0 LR5 {{cr.tmp}} ;;
    MULT.EE LR9 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; ADD LR7 LR5 {{cr.channel_stride}} ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.EE LR9 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.one}}.L ; ADD LR7 LR7 {{cr.channel_stride}} ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.EE LR9 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.one}}.L ;;
    B advance ;;
padding:
    MULT.EE LR0 CR0 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ;;
advance:
    INC LR4 1 ; INC LR3 1 ; ADD LR5 LR5 {{cr.blocks}} ;;
    BLT.S LR3 {{cr.height}} next_lane ;;
    SET LR3 CR0 ; INC LR2 1 ; INC LR9 1 ;;
    SET LR8 {{cr.full_pair}}.H ;;
    BLT.S LR9 LR8 no_wrap ;;
    SET LR9 CR0 ; INC LR10 1 ;;
no_wrap:
    SET LR5 LR10 ;;
next_lane:
    BLT.S LR4 LR6 lanes ;;
    BNE LR11 CR1 full_store ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    B after_store ;;
full_store:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
after_store:
    DEC LR11 1 ;;
    BNE LR11 CR0 outrow ;;
    BLT.S LR2 {{cr.width}} group ;;
    B channel_done ;;
zero_row:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.one}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ; DEC LR11 1 ;;
    BNE LR11 CR0 zero_row ;;
channel_done:
    DEC LR12 1 ;;
    BNE LR12 CR0 channel ;;
    {{number('LR8', k)}}
next_batch:
    ADD LR13 LR13 {{cr.channel_stride}} ; DEC LR8 1 ;;
    BNE LR8 CR0 next_batch ;;
    DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
