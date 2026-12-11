{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_weight ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set k = (channels + 127) // 128 %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ; SET LR4 CR0 ;;
INC LR4 1 ;;
SET LR10 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
row_loop:
SET LR5 LR2 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
{% for i in range(k) %}
LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR9 LR3 ;;
ADD LR9 LR9 LR3 ;;
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
DEC LR8 2 ;;
LD.MULT R0 LR12 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR12 CR0 ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR5 LR2 ; SET LR7 CR0 ;;
{% for i in range(k) %}
LD.MULT R0 LR5 {{ cr.in0 }} ;;
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR8 LR7 ;;
INC LR8 {{ k }} ;;
LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR14 LR5 ; INC LR7 1 ;;
INC LR14 {{ 8 + k }} ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR14 ;;
LD.MULT R0 LR14 {{ cr.tmp }} ; ADD LR8 LR14 {{ cr.M }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
ADD LR8 LR8 {{ cr.M }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
INC LR5 1 ;;
{% endfor %}
SET LR2 LR5 ;;
INC LR11 1 ;; 
SET LR14 CR0 ;; INC LR14 64 ;;
BLT.S LR11 LR14 row_next ;;
SET LR11 CR0 ; INC LR10 1 ;;
row_next:
BLT.S LR2 {{ cr.M }} row_loop ;;
{# Transpose the staged rows into the required channel-major output. #}
{% if out0_d1 == 1 %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
SET LR9 CR0 ;; INC LR9 {{ 8 + k }} ;;
single_batch:
{% for i in range(k) %}
SET LR4 CR0 ; SET LR10 LR9 ; SET LR13 CR0 ;;
INC LR13 {{ [128, channels - i * 128] | min - 1 }} ; ADD LR14 LR10 {{ cr.M }} ;;
ADD LR1 LR14 {{ cr.M }} ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
single_channel_{{ i }}:
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ cr.transpose_ds }}.L ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR13 single_channel_{{ i }} ;;
INC LR9 1 ;;
{% endfor %}
SET LR13 CR0 ;; INC LR13 {{ out0_d0 }} ;;
INC LR8 1 ;; BLT.S LR8 LR13 single_batch ;;
HALT ;;
{% else %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
SET LR9 CR0 ;; INC LR9 {{ 8 + k }} ;;
transpose_batch:
SET LR3 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
transpose_channel:
SET LR10 LR9 ; SET LR7 CR0 ;;
{% macro gather(n, label, ds) %}
{% if n == 1 %}
ADD LR1 LR10 LR11 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ; ADD LR14 LR1 {{ cr.M }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ cr.transpose_ds }}.L ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ; ADD LR14 LR14 {{ cr.M }} ;;
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ; INC LR10 {{ k }} ;;
{% else %}
ADD LR1 LR10 LR11 ; SET LR5 CR0 ; SET LR6 CR0 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
SET LR13 CR0 ;; INC LR13 {{ n }} ;;
gather_{{ label }}:
LD.MULT R0 LR1 {{ cr.tmp }} ; ADD LR14 LR1 {{ cr.M }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR5 {{ cr.transpose_ds }}.L ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR5 {{ cr.transpose_ds }}.L ; ADD LR14 LR14 {{ cr.M }} ;;
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR5 {{ cr.transpose_ds }}.L ; INC LR1 {{ k }} ; INC LR6 1 ;;
INC LR5 1 ;;
BLT.S LR6 LR13 gather_{{ label }} ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SUB LR10 LR1 LR11 ;;
INC LR2 1 ;;
{% endif %}
{% endmacro %}
{% if out0_d1 // 128 %}
transpose_chunks:
{{ gather(128, 'full', full) }}
SET LR13 CR0 ;; INC LR13 {{ out0_d1 // 128 }} ;;
INC LR7 1 ;;
BLT.S LR7 LR13 transpose_chunks ;;
{% endif %}
{% if out0_d1 % 128 %}
{{ gather(out0_d1 % 128, 'tail', cr.transpose_ds ~ '.H') }}
{% endif %}
INC LR3 1 ; INC LR4 1 ;;
{% if channels > 128 %}
SET LR13 CR0 ;; INC LR13 128 ;;
BLT.S LR4 LR13 transpose_no_wrap ;;
SET LR4 CR0 ; INC LR11 1 ;;
transpose_no_wrap:
{% endif %}
SET LR13 CR0 ;;
{% for j in range(channels // 128) %}INC LR13 128 ;;{% endfor %}
{% if channels % 128 %}INC LR13 {{ channels % 128 }} ;;{% endif %}
BLT.S LR3 LR13 transpose_channel ;;
SET LR13 CR0 ;; INC LR13 {{ out0_d0 }} ;;
SET LR9 LR10 ; INC LR8 1 ;;
BLT.S LR8 LR13 transpose_batch ;;
HALT ;;
{% endif %}
