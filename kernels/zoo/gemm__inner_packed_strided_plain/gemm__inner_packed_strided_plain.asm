{% set d = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}
{% set a = cr.qf_in0 ~ '.L' %}
{% set b = cr.qf_in1 ~ '.L' %}
{% set p = cr.qf_affine ~ '.L' %}
{% macro ve(reg='LR0', fmt=p, op='ADD', ds=d) %}
    MULT.VE {{ reg }} CR1 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro cv(slot, src='CR1', op='ADD', fmt=p, ds=d) %}
    MULT.RC.VE {{ slot }} {{ src }} 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro save(hi,lo,ds=d) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ p }} {{ cr.tmp }} {{ hi }} ;;
    LD.MULT R0 {{ hi }} {{ cr.tmp }} ;;
    {{ ve(op='SUB',ds=ds) }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ p }} {{ cr.tmp }} {{ lo }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; SET LR3 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0{% if i %} ; INC LR0 1{% endif %} ;;
{% endfor %}
    SET LR0 CR0 ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 LR12 ;;
    SET LR14 LR2 ; DEC LR4 1 ;;
    DEC LR14 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ cv('LR0',op='ADD.FIRST',fmt=a) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR6 LR3 ;;
    {{ cv('LR0',fmt=a) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR8 LR3 LR13 ;;
dot_row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; INC LR10 4 ;;
dot_group:
{% for j in range(32) %}
    {{ cv('LR0','LR7',fmt=a) }} ; INC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ cv('LR0','LR7',fmt=a) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if loop.last %} ; DEC LR10 1 ; BNE LR10 CR1 dot_group{% endif %} ;;
{% endfor %}
    INC LR6 1 ;;
    BLT.S LR6 LR8 dot_row ;;
    DEC LR4 1 ; LD.MULT R0 LR14 {{ cr.in1 }} ; INC LR14 1 ;;
    {{ ve(fmt=b) }} ;;
    {{ save('LR5','LR9') }}
    INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR5 LR12 tile ;;

    # Scratch: two planes of one logical row, then scalar work space.
    SET LR5 CR0 ; SET LR9 LR12 ; ADD LR8 LR12 LR12 ;;
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ p }} ; AGG.SUM.FIRST LR0 {{ d }} ;;
sum:
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ p }} ; AGG.SUM LR0 {{ d }} ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ p }} ; AGG.SUM LR0 {{ d }} ; INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR5 LR12 sum ;;

    SET LR14 LR8 ; SET LR15 LR8 ; SET LR10 CR1 ;;
    INC LR14 1 ; INC LR15 2 ;;
    {{ save('LR8','LR15',one) }}
    LD.MULT R0 LR8 {{ cr.tmp }} ;; LD.MULT.CYCLIC LR0 {{ cr.affine }} LR0 ;;
    {{ cv('LR0','LR0',op='ADD.FIRST',ds=one) }} ; LD.MULT R1 LR15 {{ cr.tmp }} ;;
    {{ cv('LR0','LR1',ds=one) }} ; LD.MULT.CYCLIC LR10 {{ cr.affine }} LR0 ;;
    {{ cv('LR0','LR0',ds=one) }} ;;
    {{ cv('LR0','LR1',ds=one) }} ;;
    {{ save('LR14','LR15',one) }}
    LD.MULT R1 LR14 {{ cr.tmp }} ; SET LR5 CR0 ; SET LR9 LR12 ;;
center:
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    {{ ve(op='ADD.FIRST') }} ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ ve() }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ d }} {{ p }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ d }} {{ p }} {{ cr.tmp }} LR5 ;;
    LD.MULT R0 LR15 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ p }} ; ACC.SUB ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    # Subtract the small mean piece before encoding the centered residual.
    {{ ve(op='SUB') }} ; ACTIVATE.QUANTIZE identity {{ d }} {{ p }} {{ cr.tmp }} LR9 ;;
    INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR5 LR12 center ;;

    SET LR5 CR0 ; SET LR9 LR12 ; SET LR10 CR1 ;;
    INC LR10 1 ;;
    LD.MULT R0 LR10 {{ cr.affine }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ one }} {{ p }} ; AGG.SUM.FIRST LR0 {{ one }} ;;
variance:
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ p }} ; AGG.SUM LR0 {{ d }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ p }} ; AGG.SUM LR0 {{ d }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ p }} ; AGG.SUM LR0 {{ d }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ p }} ; AGG.SUM LR0 {{ d }} ; INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR5 LR12 variance ;;

    # Refine the scalar reciprocal square root with one Newton correction.
    ACTIVATE.QUANTIZE rsqrt {{ one }} {{ p }} {{ cr.tmp }} LR8 ;;
    {{ save('LR14','LR15',one) }}
    LD.MULT R0 LR8 {{ cr.tmp }} ;; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    {{ cv('LR0','LR0',op='ADD.FIRST',ds=one) }} ; LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
    {{ cv('LR0','LR0',ds=one) }} ;;
    {{ save('LR14','LR15',one) }}
    LD.MULT R0 LR8 {{ cr.tmp }} ;; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ one }} {{ p }} ; ACC.ADD.FIRST ;;
    # The half constant's row also provides one by adding it twice.
    INC LR10 1 ;; LD.MULT R1 LR10 {{ cr.affine }} ;;
    {{ ve('LR1',ds=one) }} ;;
    {{ ve('LR1',ds=one) }} ;;
    {{ cv('LR0','LR0',op='SUB',ds=one) }} ; LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
    {{ cv('LR0','LR0',op='SUB',ds=one) }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ p }} {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    {{ cv('LR0','LR1',op='ADD.FIRST',ds=one) }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ p }} {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    {{ cv('LR0','LR0',op='ADD.FIRST',ds=one) }} ;;
    {{ ve(ds=one) }} ;;
    {{ save('LR14','LR15',one) }}
    LD.MULT R0 LR14 {{ cr.tmp }} ; SET LR5 CR0 ; SET LR9 LR12 ;;
output:
    LD.MULT R1 LR15 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.affine }} LR0 ; INC LR10 1 ;;
    {{ cv('LR0','LR0',op='ADD.FIRST') }} ;;
    {{ cv('LR0','LR1') }} ; LD.MULT.CYCLIC LR10 {{ cr.affine }} LR0 ; INC LR10 1 ;;
    {{ cv('LR0','LR0') }} ;;
    {{ cv('LR0','LR1') }} ;;
    # Preserve the scale across tiles while temporarily using Ra for products.
    SET LR3 LR8 ;; INC LR3 3 ;;
    SET LR4 LR3 ;; INC LR4 1 ;;
    {{ save('LR3','LR4') }}
    LD.MULT R0 LR3 {{ cr.tmp }} ;; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ p }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ d }} {{ p }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ p }} ; ACC.ADD ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ d }} {{ p }} ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.affine }} LR0 ; INC LR10 1 ;;
    {{ cv('LR0') }} ; LD.MULT.CYCLIC LR10 {{ cr.affine }} LR0 ; INC LR10 1 ;;
    {{ cv('LR0') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR5 1 ; INC LR9 1 ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    BLT.S LR5 LR12 output ;;
    SET LR3 LR6 ;;
    BLT.S LR2 LR11 row ;;
    HALT ;;
