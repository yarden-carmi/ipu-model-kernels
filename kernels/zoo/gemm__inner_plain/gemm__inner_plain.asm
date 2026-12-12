{# First draft: compute GEMM in the stated inner-lane layout. #}
{% macro mac(scalar, first=false, prefetch=true, control='') %}
MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endif %}{{ control }} ;;
{% endmacro %}
{% macro chunk(label, count, limit, next_chunk='') %}
LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR6 CR0 ;;
LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% if count > 1 %} ; DEC LR6 1{% endif %} ;;
{% if count > 1 %}
{{ label }}:
{{ mac('LR6', control=' ; INC LR6 1 ; BLT.S LR6 ' ~ limit ~ ' ' ~ label) }}
{% endif %}
{{ mac('LR6', prefetch=false, control=(' ; INC LR6 1' if count > 1 else '') ~ next_chunk) }}
{% endmacro %}
{% macro add_store(ds) %}
SET LR5 LR10 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
INC LR5 1 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% endmacro %}
SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
SET LR10 CR0 ;;
DEC LR10 1 ;;
row:
SET LR11 CR0 ; SET LR4 CR0 ;;
DEC LR4 1 ;;
block:
SET LR2 LR8 ; SET LR3 CR0 ;;
DEC LR2 1 ;;
{{ mac('CR0', first=true, prefetch=false, control=' ; INC LR4 1') }}
{% if s0_k >= 128 %}
{% for i in range(s0_k // 128) %}
{{ chunk('full_lane_' ~ i, 128, lr.full_lane_limit) }}
{% endfor %}
{% endif %}
{% if s0_k % 128 %}
{{ chunk('tail_lane', s0_k % 128, lr.tail_lane_limit) }}
{% endif %}
INC LR11 1 ; BLT.S LR11 {{ cr.blocks }} full_store ;;
{{ add_store(cr.tail) }}
ADD LR8 LR8 {{ cr.chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.rows }} row ;;
B norm_start ;;
full_store:
{{ add_store(cr.full) }}
B block ;;
norm_start:
SET LR6 CR0 ;;
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR6 ;;
{% endfor %}
SET LR2 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
INC LR3 128 ;;
norm_row:
SET LR5 LR2 ; MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
{% for i in range((s2_channels + 127) // 128) %}
LD.MULT.CYCLIC LR5 {{ cr.out0 }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.L ; INC LR5 1 ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
SET LR7 CR0 ;;
{% for i in range(((s0_n + 127) // 128 * (s0_k + 1) + (s0_n + 127) // 128) // 255) %}INC LR7 255 ;;{% endfor %}
INC LR7 {{ ((s0_n + 127) // 128 * (s0_k + 1) + (s0_n + 127) // 128) % 255 }} ; LD.MULT.CYCLIC LR7 {{ cr.coeff }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.coeff }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR5 LR2 ; SET LR7 CR0 ;;
{% for i in range(((s0_n + 127) // 128 * (s0_k + 1)) // 255) %}INC LR7 255 ;;{% endfor %}
INC LR7 {{ ((s0_n + 127) // 128 * (s0_k + 1)) % 255 }} ;;
{% for i in range((s2_channels + 127) // 128) %}
LD.MULT R0 LR5 {{ cr.out0 }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.coeff }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
INC LR5 1 ; INC LR7 1 ;;
{% endfor %}
SET LR2 LR5 ; INC LR9 1 ; BLT.S LR9 {{ cr.rows }} norm_row ;;
HALT ;;
