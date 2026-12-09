{% macro chunk(count, label) %}
 LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 {{ cr.minusone }} ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR1 ;;
{% if count == 128 %}
{{ label }}:
{% for a in range(4) %}{% for b in range(32) %}
 MULT.RC.VE LR9 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if not (loop.last and a == 3) %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR1{% endif %} ;;
{% endfor %}{% endfor %}
 DEC LR7 1 ; BNE LR7 CR1 {{ label }}_next ;;
 B {{ label }}_end ;;
{{ label }}_next:
 LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 {{ cr.minusone }} ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR1 ; B {{ label }} ;;
{{ label }}_end:
{% else %}
{{ label }}:
 MULT.RC.VE LR9 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR1{% if count > 1 %} ; BLT.S LR3 {{ cr.lastweight }} {{ label }}{% endif %} ;;
{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
 SET LR9 CR0 ;;
spatial:
 SET LR6 {{ cr.minusone }} ; SET LR10 {{ cr.channels }} ;;
channel:
 SET LR4 LR6 ; SUB LR2 LR8 LR1 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 {{ cr.fullchunks }} ;;
{% if k >= 128 %}{{ chunk(128, 'full_chunk') }}{% endif %}
{% if k % 128 %}{{ chunk(k % 128, 'partial_chunk') }}{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.rowtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
 INC LR9 16 ; BLT.S LR9 {{ cr.shiftlast }} next_spatial ;;
 SET LR9 CR0 ; INC LR8 1 ;;
next_spatial:
 DEC LR12 1 ; BNE LR12 CR1 spatial ;;
 HALT ;;
