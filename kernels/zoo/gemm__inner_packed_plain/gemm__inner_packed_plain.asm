{% if packed %}
{# Keep all coefficients for one output channel resident in R0. #}
SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{% if in0_d0 > 1 %}
SET LR10 CR0 ; SET LR12 {{ cr.in0_d0 }} ;;
packed_batch:
SET LR4 CR0 ;;
{% endif %}
SET LR6 {{ cr.n }} ; DEC LR5 1 ;;
packed_channel:
LD.MULT R0 LR4 {{ cr.w }} ; SET LR8 {% if in0_d0 > 1 %}LR10{% else %}CR0{% endif %} ; SET LR9 {{ cr.pitch }} ;;
packed_row:
SET LR3 CR0 ; SUB LR2 LR8 {{ cr.pitch }} ;;
DEC LR3 1 ;;
MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.pitch }} ;;
{% macro packed_mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% if k > 1 %}
packed_dot:
{{ packed_mac() }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.pitch }} ; BNE LR3 {{ cr.end }} packed_dot ;;
{% endif %}
{{ packed_mac() }} ; INC LR3 1 ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; DEC LR9 1 ;;
BNE LR9 CR0 packed_row ;;
INC LR4 1 ; DEC LR6 1 ;;
BNE LR6 CR0 packed_channel ;;
{% if in0_d0 > 1 %}
INC LR5 1 ; ADD LR10 LR10 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR0 packed_batch ;;
{% endif %}
HALT ;;
{% else %}
{% macro mac(s, first=false) %}MULT.RC.VE LR1 {{ s }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
SET LR12 {{ cr.in0_d0 }} ;;
batch:
SET LR13 {{ cr.n }} ; SET LR9 CR0 ;;
feature:
SET LR14 {{ cr.pitch }} ; SET LR8 LR10 ;;
row:
SET LR7 LR9 ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ;;
{{ mac('CR1', true) }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ;;
{{ mac('CR1') }} ; INC LR7 1 ;;
{% for c in range((k + 127) // 128) %}
{% for plane in range(2) %}
LD.MULT R0 LR7 {{ cr.w }} ; SET LR6 LR8 ;;
INC LR7 1 ;;
{% if c %}SET LR4 {{ cr.pitch }} ;;
{% for x in range(7) %}ADD LR4 LR4 LR4 ;;
{% endfor %}
{% for x in range(c) %}ADD LR6 LR6 LR4 ;;
{% endfor %} {% endif %}
SET LR5 {{ cr.end }} ; SET LR3 CR0 ;;
DEC LR3 1 ;;
{% if k - c * 128 < 128 and c %} SET LR5 {{ cr.k }} ; {% for _ in range(c) %}DEC LR5 64 ;; DEC LR5 64 ;;{% endfor %}{% endif %}
LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ;;
{% if ([128, k - c * 128] | min) % 2 == 0 %}
{% if [128, k - c * 128] | min > 2 %}
SET LR4 LR5 ;; DEC LR4 4 ;;
tap_{{ c }}_{{ plane }}:
{{ mac('LR3') }} ; INC LR3 1 ; ADD LR6 LR6 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ;;
{{ mac('LR3') }} ; INC LR3 1 ; ADD LR6 LR6 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ; BNE LR3 LR4 tap_{{ c }}_{{ plane }} ;;
{% endif %}
{{ mac('LR3') }} ; INC LR3 1 ; ADD LR6 LR6 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ;;
{{ mac('LR3') }} ; INC LR3 1 ;;
{% else %}
DEC LR5 1 ;;
{% if [128, k - c * 128] | min > 1 %}
tap_{{ c }}_{{ plane }}:
{{ mac('LR3') }} ; INC LR3 1 ; ADD LR6 LR6 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ; DEC LR5 1 ; BNE LR5 CR1 tap_{{ c }}_{{ plane }} ;;
{% endif %}
{{ mac('LR3') }} ; INC LR3 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% if in0_d3 <= 128 and in0_d2 > 128 // in0_d3 and in0_d2 % (128 // in0_d3) %}
BEQ LR14 CR1 last_row ;;
{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
{% if in0_d3 <= 128 and in0_d2 > 128 // in0_d3 and in0_d2 % (128 // in0_d3) %}
B row_done ;;
last_row:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
row_done:
{% endif %}
INC LR11 1 ; INC LR8 1 ; DEC LR14 1 ;; BNE LR14 CR0 row ;;
SET LR9 LR7 ; DEC LR13 1 ;; BNE LR13 CR0 feature ;;
ADD LR10 LR10 {{ cr.batch_stride }} ; DEC LR12 1 ;; BNE LR12 CR0 batch ;;
HALT ;;
{% endif %}
