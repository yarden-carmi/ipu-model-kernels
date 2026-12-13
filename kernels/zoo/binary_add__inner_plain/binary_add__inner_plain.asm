{% macro gather(n, label, mask) %}
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    DEC LR5 1 ;;
    {% if n > 1 %}
    SET LR13 CR0 ;;
    INC LR13 {{ n - 2 }} ;;
{{ label }}:
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR4 1 ; INC LR5 1 ; INC LR6 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ; BLT.S LR6 LR13 {{ label }} ;;
    {% endif %}
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR4 1 ; INC LR5 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    INC LR10 128 ;;
row:
    SET LR4 LR2 ; SET LR9 CR0 ;;
{% if out0_d2 // 128 > 0 %}
chunk:
    {{ gather(128, 'gather_full', 'CR15.L') }}
    INC LR9 1 ;;
    {% if out0_d2 // 128 > 1 %}
    SET LR12 CR0 ;;
    INC LR12 {{ out0_d2 // 128 }} ;;
    BLT.S LR9 LR12 chunk ;;
    {% endif %}
{% endif %}
{% if out0_d2 % 128 %}
    {{ gather(out0_d2 % 128, 'gather_tail', cr.tail ~ '.L') }}
{% endif %}
    INC LR3 1 ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.total }} done ;;
    BEQ LR7 {{ cr.height }} next_batch ;;
    BEQ LR3 LR10 next_block ;;
    BEQ LR0 CR0 row ;;
next_block:
    SET LR3 CR0 ; ADD LR2 LR2 {{ cr.width }} ; BEQ LR0 CR0 row ;;
next_batch:
    SET LR3 CR0 ; SET LR7 CR0 ; ADD LR2 LR2 {{ cr.width }} ; BEQ LR0 CR0 row ;;
done:
    HALT ;;
