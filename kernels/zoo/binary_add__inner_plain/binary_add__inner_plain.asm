{% set d = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro vec(op,fmt=q) %}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro save(ptr,mask=d,fn='identity') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ mask }} {{ q }} {{ cr.tmp }} {{ ptr }}
{% endmacro %}
{% macro split(ptr,mask=d,broadcast=false) %}
    {{ save(ptr,mask) }} ;;
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    {% if broadcast %}MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB{% else %}{{ vec('SUB') }}{% endif %} ; INC {{ ptr }} 1 ; {{ save(ptr,mask) }} ;;
{% endmacro %}
{% macro average() %}
    SET LR15 CR0 ;;
    {{ split('LR15',one) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR15 {{ cr.tmp }} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
{% endmacro %}

    {% for i in range(5) %}
    {% if i %}INC LR7 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR7 ;;
    {% endfor %}
    INC LR8 128 ; INC LR12 7 ; INC LR13 2 ;;
    SET LR9 LR8 ; INC LR14 3 ;;
    INC LR9 128 ; SET LR7 CR0 ;;
    INC LR7 1 ;;
    SET LR10 LR9 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR9 ;;
    INC LR10 128 ; LD.MULT.CYCLIC LR7 {{ cr.coeff }} LR10 ;;

row:
    SET LR1 LR3 ; SET LR2 LR4 ; ADD LR5 LR3 {{ cr.blocks }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ q }} ; AGG.SUM.FIRST LR0 {{ d }} ;;
sum:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; AGG.SUM LR0 {{ d }} ; LD.MULT R0 LR2 {{ cr.addend }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM LR0 {{ d }} ; LD.MULT R0 LR2 {{ cr.addend }} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM LR0 {{ d }} ; INC LR2 1 ; BLT.S LR1 LR5 sum ;;
    {{ average() }}
    SET LR15 LR13 ; SET LR1 LR3 ; SET LR2 LR4 ;;
    {{ split('LR15',one) }}
    SET LR6 CR0 ;;
    INC LR6 8 ;;
center:
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ vec('ADD.FIRST',iq) }} ; LD.MULT R0 LR2 {{ cr.addend }} ; INC LR1 1 ;;
    {{ vec('ADD') }} ; LD.MULT R0 LR2 {{ cr.addend }} ; INC LR2 1 ;;
    {{ vec('ADD') }} ; INC LR2 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    {{ split('LR6') }}
    INC LR6 1 ; BLT.S LR1 LR5 center ;;

    SET LR6 CR0 ; SET LR1 LR3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ q }} ; AGG.SUM.FIRST LR0 {{ d }} ; INC LR6 8 ;;
variance:
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ q }} ; AGG.SUM LR0 {{ d }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    {% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; AGG.SUM LR0 {{ d }} ;;
    {% endfor %}
    INC LR6 1 ; INC LR1 1 ;;
    BLT.S LR1 LR5 variance ;;
    {{ average() }}
    SET LR7 CR0 ; SET LR6 CR0 ; SET LR1 LR3 ;;
    INC LR7 2 ; INC LR6 8 ; SET LR11 CR0 ; LD.MULT R0 LR7 {{ cr.coeff }} ;;
    {{ vec('ADD') }} ; {{ save('LR12',one,'rsqrt') }} ;;

    {# Newton correction, kept separately so the seed is not rounded again. #}
    SET LR15 CR0 ;;
    {{ split('LR15',one) }}
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR8 ;;
    MULT.RC.VS LR8 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; SET LR15 LR13 ;;
    {{ split('LR15',one) }}
    LD.MULT.CYCLIC LR13 {{ cr.tmp }} LR0 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR7 {{ cr.coeff }} ; SET LR15 CR0 ;;
    {{ vec('ADD.FIRST') }} ; LD.MULT R0 LR15 {{ cr.tmp }} ;;
    {% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB {% if j == 0 %}; INC LR15 1 ; LD.MULT R0 LR15 {{ cr.tmp }}{% endif %} ;;
    {% endfor %}
    INC LR15 3 ; {{ save('LR15',one) }} ;;
    LD.MULT R0 LR15 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; {{ save('LR15',one) }} ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR7 {{ cr.coeff }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; INC LR7 2 ;;
    {{ save('LR7',one) }} ;;

affine:
    LD.MULT R0 LR12 {{ cr.tmp }} ; SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR11 {{ cr.gamma }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR7 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.gamma }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; INC LR15 4 ; DEC LR11 1 ;;
    {{ split('LR15') }}
    DEC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.beta }} ; INC LR6 1 ;;
    {{ vec('ADD') }} ; LD.MULT R0 LR11 {{ cr.beta }} ; INC LR11 1 ;;
    {{ vec('ADD') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR11 1 ;;
    INC LR1 1 ;;
    BLT.S LR1 LR5 affine ;;
    SET LR3 LR5 ; SET LR4 LR2 ; BLT.S LR5 {{ cr.total }} row ;;
    HALT ;;
