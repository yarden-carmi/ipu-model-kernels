{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // (2 ** bit)) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 DEC LR5 1 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
batch:
 SET LR1 CR0 ; SET LR2 LR11 ; SET LR9 CR0 ;;
head:
 SET LR8 CR0 ;;
column:
{% for chunk in range((out0_d2 + 127) // 128) %}
{% set count = [128, out0_d2 - chunk * 128] | min %}
 {{ number('LR3', chunk * 128 * ((in0_d2 + 127) // 128)) }}
 ADD LR3 LR3 LR2 ; SET LR4 CR0 ;;
 DEC LR4 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
 {% if count > 1 %}
 {{ number('LR6', count - 1) }}
gather_{{chunk}}:
 MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR3 LR3 {{ cr.input_chunks }} ; DEC LR6 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BNE LR6 CR1 gather_{{chunk}} ;;
 {% endif %}
 MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endfor %}
 INC.MODP2 LR1 CR1 7 ; INC LR8 1 ;;
 BNE LR1 CR0 no_wrap ;;
 INC LR2 1 ;;
no_wrap:
 BLT.S LR8 {{ cr.width_last }} column ;;
 INC LR9 1 ; BLT.S LR9 {{ cr.head_last }} head ;;
 ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR10 1 ; BLT.S LR10 {{ cr.batch_last }} batch ;;
 HALT ;;
