{# The producer layout requires gathering rows into packed output lanes. #}
{% macro group(label, count, mask) %}
    SET LR4 CR0 ; SET LR5 LR2 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if count > 1 %}
{{ label }}_gather:
    MULT.EE LR6 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_one }}.H ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.full_one }}.H ; ADD LR5 LR5 {{ cr.column_pairs }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR4 LR9 {{ label }}_gather ;;
{% endif %}
    MULT.EE LR6 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_one }}.H ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.full_one }}.H ; ADD LR5 LR5 {{ cr.column_pairs }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR2 LR5 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
zloop:
    SET LR2 LR7 ;;
{% if out0_d1 // 64 %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 {{ out0_d1 // 64 - 1 }} ; INC LR9 62 ;;
groups:
    {{ group('full', 64, 'CR15.L') }}
    DEC LR8 1 ; BNE LR8 CR0 groups ;;
{% endif %}
{% if out0_d1 % 64 %}
    SET LR9 CR0 ;;
    INC LR9 {{ [out0_d1 % 64 - 2, 0] | max }} ;;
    {{ group('tail', out0_d1 % 64, 'CR15.H') }}
{% endif %}
    INC LR1 1 ; INC.MODP2 LR6 CR1 7 ; BLT.S LR1 {{ cr.wrap_pairs }} znext ;;
    HALT ;;
znext:
    BNE LR6 CR0 zloop ;;
    INC LR7 1 ; B zloop ;;
