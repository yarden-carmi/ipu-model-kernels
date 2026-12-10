{% macro pixel_loop(tag) %}
    SET LR6 CR0 ; SET LR2 LR13 ;;
{{tag}}_y:
    SET LR9 LR4 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.coeff}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.coeff}} ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.coeff}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1{% if k <= 128 %} ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0{% endif %} ;;
{% if k > 128 %}
{{tag}}_chunk:
    INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.coeff}} ;;
    INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; LD.MULT R0 LR9 {{cr.coeff}} ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ;;
    LD.MULT R0 LR9 {{cr.coeff}} ;;
    INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ;;
    BLT.S LR10 {{cr.chunks}} {{tag}}_chunk ;;
    LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; ADD LR2 LR2 {{cr.ystep}} ; INC LR6 1 ;;
    INC LR7 1 ;;
{% if k > 128 %}    DEC LR2 {{(k-1)//128}} ;; {% endif %}
    BLT.S LR7 {{cr.lanes}} {{tag}}_nostore ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; SET LR7 CR0 ;;
{{tag}}_nostore:
    BLT.S LR6 LR11 {{tag}}_y ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 {{in0_d2}} ; INC LR12 {{in0_d3}} ; SET LR15 CR0 ;;
channel:
    SET LR13 CR0 ; SET LR8 CR0 ; SET LR14 LR15 ;;
    INC LR15 {{(out0_d2 + 127) // 128}} ;;
pair:
    SET LR7 CR0 ; SET LR3 LR14 ; ADD LR14 LR14 {{cr.outstep}} ;;
    {{pixel_loop('first')}}
    ADD LR13 LR13 {{cr.chunks}} ; INC LR8 1 ;;
{% if in0_d2%128 %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.odd_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ;;
{% endif %}
    BLT.S LR8 LR12 pair ;;
channel_end:
    ADD LR4 LR4 {{cr.coeffstep}} ; INC LR5 1 ;;
    BLT.S LR5 {{cr.n}} channel ;;
    HALT ;;
