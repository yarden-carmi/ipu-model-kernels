{% set iq = cr.qf_in0 ~ '.L' %}
{% set gq = iq %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set k = (channels + 127) // 128 %}
{% set tiled = false %}
{% macro indices(lo, hi) -%}
SET {{ lo }} {{ cr.final_scale }} ; SET {{ hi }} {{ cr.transpose_ds }}
{%- endmacro %}
{% macro tile_gather() -%}
MULT.VE LR14 {{ cr.input_scale }} 0 LR14 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR13 {{ in0_d1 // 128 }}
{%- endmacro %}
{% macro tile_extract() -%}
MULT.VE LR14 CR1 0 LR14 {{ full }} {{ gq }} ; ACC.RESHAPE LRD0 LRD2 0
{%- endmacro %}
{% macro gather_lane() -%}
MULT.EE LR11 {{ cr.input_scale }} 0 LR14 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7
{%- endmacro %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if false %}
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
SET LR6 LR15 ; DEC LR1 2 ;;
DEC LR6 1 ;;
clear_output:
ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; BLT.S LR6 {{ lr.output_rows }} clear_output ;;
{% endif %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ; SET LR4 CR0 ;;
INC LR4 1 ;;
{% if out0_d1 > 1 %}SET LR10 CR0 ; SET LR11 CR0 ;;{% endif %}
{% if tiled %}
{# Read each packed input row once per eight tokens. Store 8x16 microtiles,
   then assemble contiguous channel chunks for the existing RMS arithmetic. #}
tile_loop:
SET LR9 LR2 ; SET LR13 LR10 ; SET LR14 CR0 ;;
SET LR5 CR0 ; SET LR7 CR0 ;;
{{ indices('LR0', 'LR1') }} ;;
ADDB LRD0 LR11 ; INC LR5 {{ 8 + k }} ; INC LR7 {{ channels // 16 }} ;;
tile_slice:
{{ indices('LR2', 'LR3') }} ; SET LR6 CR0 ; LD.MULT R0 LR13 {{ cr.input_view }} ;;
{% for shift in range(4) %}
ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3{% if loop.last %} ; INC LR6 13{% endif %} ;;
{% endfor %}
{{ tile_gather() }} ; LD.MULT R0 LR13 {{ cr.input_view }} ;;
tile_channel:
{{ tile_gather() }} ; ADDBI LRD2 1 ; LD.MULT R0 LR13 {{ cr.input_view }} ; DEC LR6 1 ; BNE LR6 CR0 tile_channel ;;
{{ tile_gather() }} ; ADDBI LRD2 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.tmp }} LR5 ;;
INC LR5 1 ; DEC LR7 1 ;;
BNE LR7 CR0 tile_slice ;;
SET LR2 LR9 ;;
{% endif %}
row_loop:
{% if tiled %}
SET LR9 LR2 ; SET LR14 CR0 ; SET LR13 LR11 ;;
SET LR7 CR0 ;;
INC.MODP2 LR13 CR0 3 ; INC LR7 {{ 8 + k }} ;;
{% for shift in range(4) %}
ADD LR13 LR13 LR13{% if loop.last %} ; SET LR5 CR0 ; LD.MULT R0 LR7 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
INC LR5 7 ;;
{# Reuse the source indices within each chunk; the second extraction
   prefetches the next microtile, including across chunk boundaries. #}
{% for i in range(k) %}
{{ indices('LR2', 'LR3') }} ;;
{% for piece in range(8) %}
{% if loop.first %}{{ indices('LR0', 'LR1') }} ;;{% endif %}
{{ tile_extract() }}{% if loop.first %} ; ADDB LRD0 LR13{% else %} ; ADDBI LRD0 -8 ; ADDBI LRD2 8{% endif %}{% if loop.last %} ; INC LR5 1{% endif %} ;;
{{ tile_extract() }} ; ADDBI LRD0 8 ; ADDBI LRD2 8{% if not loop.last or i + 1 < k %} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }}{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.tmp }} LR5{% endif %} ;;
{% endfor %}
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 LR9 ;;
SET LR3 CR0 ;; INC LR3 128 ;;
{% elif false %}
SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
{% for i in range(k) %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ;;
SET LR10 CR0 ;; INC LR10 {{ [128, channels - i * 128] | min }} ;;
gather_{{ i }}:
LD.MULT R0 LR13 {{ cr.input_view }} ;;
MULT.EE LR15 {{ cr.input_scale }} 0 LR15 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR13 1 ;;
ADDBI LRD2 1 ; DEC LR10 1 ;; BNE LR10 CR0 gather_{{ i }} ;;
SET LR5 CR0 ;; INC LR5 {{ 8 + i }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.tmp }} LR5 ;;
{% endfor %}
SET LR2 CR0 ; SET LR3 CR0 ;; INC LR3 128 ;;
{% elif false %}
SET LR9 LR2 ; SET LR13 LR10 ; SET LR14 CR0 ;;
{% for i in range(k) %}
{% set n = [128, channels - i * 128] | min %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR13 {{ cr.input_view }} ;;
{# Peel the endpoints so the pipelined loads never leave the chunk. #}
{% if n > 1 %}
{{ gather_lane() }} ; INC LR13 {{ (in0_d1 + 127) // 128 }} ; LD.MULT R0 LR13 {{ cr.input_view }}{% if n > 3 %} ; INC LR6 {{ n - 3 }}{% endif %} ;;
{% if n > 2 %}
gather_rows_{{ i }}:
{{ gather_lane() }} ; ADDBI LRD2 1 ; INC LR13 {{ (in0_d1 + 127) // 128 }} ; LD.MULT R0 LR13 {{ cr.input_view }}{% if n > 3 %} ; DEC LR6 1 ; BNE LR6 CR0 gather_rows_{{ i }}{% endif %} ;;
{% endif %}
{% endif %}
{{ gather_lane() }}{% if n > 1 %} ; ADDBI LRD2 1{% endif %} ; INC LR13 {{ (in0_d1 + 127) // 128 }} ; SET LR5 CR0 ;;
INC LR5 {{ 8 + i }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.tmp }} LR5 ;;
{% endfor %}
SET LR2 LR9 ; SET LR3 CR0 ;; INC LR3 128 ;;
{% endif %}
SET LR5 LR2 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.input_view }} LR3 ;;
{% for i in range(k) %}
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ gq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.input_view }} LR3{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
DEC LR8 2 ; LD.MULT R0 LR12 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR12 CR0 ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR5 LR2 ; SET LR7 CR0 ;;
LD.MULT R0 LR5 {{ cr.input_view }} ;;
{% for i in range(k) %}
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ gq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; SET LR8 LR7 ;;
INC LR8 {{ k }} ; LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD ; INC LR7 1 ; SET LR13 LR5 ; SET LR8 LR5 ;;
INC LR13 {{ 8 + k }} ; ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.tmp }} LR13 ; INC LR5 1 ;;
{% if true %}
LD.MULT R0 LR13 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.input_view }}{% endif %} ;;
{% elif not loop.last %}
LD.MULT R0 LR5 {{ cr.input_view }} ;;
{% endif %}
{% endfor %}
SET LR2 LR5{% if out0_d1 > 1 %} ; SET LR8 CR0{% endif %} ;;
{% if tiled %}
BGE.S LR2 {{ lr.M }} end ;;
INC LR11 1 ; INC LR8 128 ;;
BLT.S LR11 LR8 tile_no_carry ;;
SET LR11 CR0 ; INC LR10 1 ;;
tile_no_carry:
SET LR8 LR11 ;;
INC.MODP2 LR8 CR0 3 ;;
BNE LR8 CR0 row_loop ;;
B tile_loop ;;
end:
{% elif out0_d1 > 1 %}
INC LR11 1 ; INC LR8 128 ;; BLT.S LR11 LR8 no_row_carry ;;
SET LR11 CR0 ; INC LR10 1 ;;
no_row_carry:
{% endif %}
{% if not tiled %}BLT.S LR2 {{ lr.M }} row_loop ;;{% endif %}
{% if rows % 16 %}
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
{% set extra = ((rows + 15) // 16 * 16 - rows) * k %}
{% if extra <= 32 %}
DEC LR2 1 ;;
{% for i in range(extra) %}
ACTIVATE.QUANTIZE identity {{ cr.transpose_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% else %}
{% for i in range(extra // 255) %}INC LR8 255 ;;{% endfor %}
{% if extra % 255 %}INC LR8 {{ extra % 255 }} ;;{% endif %}
clear_padding:
ACTIVATE.QUANTIZE identity {{ cr.transpose_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ; DEC LR8 1 ;;
BNE LR8 CR0 clear_padding ;;
{% endif %}
{% endif %}
{% if true %}
{% if false %}
DEC {{ lr.output_rows }} 1 ;;
clear_packed_tail:
ACTIVATE.QUANTIZE identity {{ cr.transpose_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ; BLT.S LR2 {{ lr.output_rows }} clear_packed_tail ;;
{% endif %}
HALT ;;
{% else %}
{% if false %}
SET LR6 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
INC LR6 {{ 8 + k }} ; DEC LR11 1 ;;
{% for chunk in range(k) %}
SET LR4 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
DEC LR4 1 ; {% if [128, channels - chunk * 128] | min > 1 %}INC LR7 {{ [128, channels - chunk * 128] | min - 2 }}{% else %}DEC LR7 1{% endif %} ;;
transpose_fast_{{ chunk }}:
MULT.EE LR4 CR1 0 LR14 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.transpose_ds }}.L ; INC LR4 1 ; INC LR11 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; BLT.S LR4 LR7 transpose_fast_{{ chunk }} ;;
{% if not loop.last %}INC LR6 1 ;;{% endif %}
{% endfor %}
HALT ;;
{% else %}
SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
SET LR9 CR0 ;;
transpose_batch2:
SET LR12 CR0 ;;
transpose_channel2:
{% for slot in range(1) %}
SET LR4 LR12 ; SET LR6 LR10 ;;
{% for chunk in range(1, k) %}
SET LR7 CR0 ;; {% for j in range(chunk) %}INC LR7 128 ;;{% endfor %}
BLT.S LR12 LR7 chunk_done2_{{ slot }}_{{ chunk }} ;;
DEC LR4 128 ; INC LR6 1 ;;
chunk_done2_{{ slot }}_{{ chunk }}:
{% endfor %}
INC LR6 {{ 8 + k }} ; SET LR8 CR0 ; SET LR13 CR0 ;;
{% if slot %}INC LR8 {{ slot * out0_d1 }} ;;{% endif %}
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.transpose_ds }}.L ; INC LR6 {{ k }} ;;
{% if out0_d1 > 1 %}
{% set nrows = [64, out0_d1] | min %}
{% if nrows > 2 %}
SET LR7 CR0 ;; INC LR7 {{ nrows - 2 }} ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
transpose_row2_{{ slot }}:
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.transpose_ds }}.L ; INC LR8 1 ; INC LR6 {{ k }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; BLT.S LR8 LR7 transpose_row2_{{ slot }} ;;
{% else %}
LD.MULT R0 LR6 {{ cr.tmp }} ;;
{% endif %}
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.transpose_ds }}.L ; INC LR8 1 ;;
{% endif %}
INC LR12 1 ;;
{% endfor %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
INC LR11 {{ (out0_d1 + 63) // 64 }} ;;
SET LR7 CR0 ;; {% for chunk in range(channels // 128) %}INC LR7 128 ;;{% endfor %}{% if channels % 128 %} INC LR7 {{ channels % 128 }} ;;{% endif %}
BLT.S LR12 LR7 transpose_channel2 ;;
{% if out0_d1 > 64 %}
{% for i in range(k) %}INC LR10 64 ;;{% endfor %}
INC LR9 1 ; SET LR7 CR0 ;;
SET LR11 LR9 ;;
INC LR7 {{ (out0_d1 + 63) // 64 }} ;;
BLT.S LR9 LR7 transpose_batch2 ;;
{% endif %}
HALT ;;
{% endif %}
{% if false %}
{# Transpose the staged channel-major rows to rows along the output lane axis. #}
{% if out0_d1 == 1 and out0_d0 == 1 and k <= 32 %}
SET LR7 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
INC LR6 {{ 8 + k }} ; DEC LR7 1 ;;
{% for chunk in range(k) %}
SET LR4 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
{% if [128, channels - chunk * 128] | min > 1 %}INC LR13 {{ ([128, channels - chunk * 128] | min) - 1 }} ;;{% endif %}
transpose_single_{{ chunk }}:
MULT.EE LR4 CR1 0 LR14 {{ full }} {{ q }} ; AGG.SUM.FIRST LR14 {{ cr.transpose_ds }}.L ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
INC LR4 1 ; BLT.S LR4 LR13 transpose_single_{{ chunk }} ;;
{% if not loop.last %}INC LR6 1 ;;{% endif %}
{% endfor %}
HALT ;;
{% else %}
{% macro group(n, label) %}
SET LR8 CR0 ; SET LR12 LR6 ; SET LR13 CR0 ;;
INC LR13 {{ n }} ;;
LD.MULT R0 LR12 {{ cr.tmp }} ;;
MULT.EE LR4 CR1 0 LR14 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.transpose_ds }}.L ; INC LR12 {{ k }} ;;
INC LR8 1 ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full if n == 128 else cr.transpose_ds ~ '.H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
INC LR7 1 ;;
{% endmacro %}
SET LR4 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
INC LR10 {{ 8 + k }} ; SET LR11 CR0 ; SET LR14 CR0 ;;
transpose_batch:
SET LR6 LR10 ; SET LR4 CR0 ; SET LR11 CR0 ;;
transpose_channel:
{% if out0_d1 // 128 %}
SET LR9 CR0 ;;
transpose_group:
{{ group(128, 'transpose_lane') }}
{% for i in range(k) %}INC LR6 128 ;;{% endfor %}
INC LR9 1 ; SET LR13 CR0 ;;
{% for i in range((out0_d1 // 128) // 255) %}INC LR13 255 ;;{% endfor %}
{% if (out0_d1 // 128) % 255 %}INC LR13 {{ (out0_d1 // 128) % 255 }} ;;{% endif %}
BLT.S LR9 LR13 transpose_group ;;
{% for i in range(k * (out0_d1 // 128)) %}DEC LR6 128 ;;{% endfor %}
{% endif %}
{% endif %}
{% if out0_d1 % 128 %}
{% for i in range(k * (out0_d1 // 128)) %}INC LR6 128 ;;{% endfor %}
{{ group(out0_d1 % 128, 'transpose_tail_lane') }}
{% for i in range(k * (out0_d1 // 128)) %}DEC LR6 128 ;;{% endfor %}
{% endif %}
INC LR4 1 ; INC LR11 1 ; SET LR13 CR0 ;;
INC LR13 128 ;;
BLT.S LR4 LR13 transpose_no_chunk ;;
SET LR4 CR0 ; INC LR6 1 ;;
transpose_no_chunk:
SET LR13 CR0 ;;
{% for i in range(channels // 255) %}INC LR13 255 ;;{% endfor %}
{% if channels % 255 %}INC LR13 {{ channels % 255 }} ;;{% endif %}
BLT.S LR11 LR13 transpose_channel ;;
HALT ;;
{% endif %}

{% if false %}
transpose_start:
SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
transpose_batch_new:
SET LR12 CR0 ;;
transpose_channel_new:
SET LR4 LR12 ; SET LR6 LR10 ; SET LR0 CR0 ;; SET LR13 CR0 ;;
{% if channels > 128 %}
{# LR4 is the lane, LR6 starts at the corresponding channel chunk. #}
{% for chunk in range(1, k) %}
SET LR7 CR0 ;; INC LR7 {{ chunk * 128 }} ;;
BLT.S LR12 LR7 transpose_chunk_done_{{ chunk }} ;;
DEC LR4 128 ; INC LR6 1 ;;
transpose_chunk_done_{{ chunk }}:
SET LR13 CR0 ;;
{% endfor %}
{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 {{ (out0_d1 + 127) // 128 }} ; INC LR12 1 ;;
SET LR7 CR0 ;; {% for chunk in range(channels // 128) %}INC LR7 128 ;;{% endfor %}{% if channels % 128 %} INC LR7 {{ channels % 128 }} ;;{% endif %}
BLT.S LR12 LR7 transpose_channel_new ;;
{% for chunk in range(k) %}INC LR10 128 ;;{% endfor %} INC LR14 1 ;;
SET LR7 CR0 ;; INC LR7 {{ (rows + 127) // 128 }} ;;
BLT.S LR14 LR7 transpose_batch_new ;;
HALT ;;
{% endif %}

{# Transpose the completed rows into the required row-axis lane layout. #}
{% if false %}
{% macro add_const(reg, value) %}
{% for i in range(value // 255) %}INC {{ reg }} 255 ;;{% endfor %}
{% if value % 255 %}INC {{ reg }} {{ value % 255 }} ;;{% endif %}
{% endmacro %}
{% macro transpose_group(n, name) %}
{% if false %}
SET LR6 LR10 ; SET LR7 LR11 ; SET LR4 CR0 ;; SET LR8 CR0 ;;
SET LR12 CR0 ; SET LR13 CR0 ;; INC LR12 128 ;;
{{ add_const('LR13', channels // 2) }}
{% if channels // 2 %}
{{ name }}_packed_pair:
{% for p in range(2) %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; SET LR5 LR6 ;;
{% if p %}INC LR0 1 ;;{% endif %}
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ cr.transpose_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ;; INC LR4 1 ;;
BLT.S LR4 LR12 {{ name }}_pair_continue_{{ p }} ;;
SET LR4 CR0 ; INC LR6 3 ;;
{{ name }}_pair_continue_{{ p }}:
{% endfor %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR8 1 ;; INC LR7 1 ;;
BLT.S LR8 LR13 {{ name }}_packed_pair ;;
{% endif %}
{{ add_const('LR10', n * k * 3) }} INC LR11 1 ;;
{% else %}
SET LR6 LR10 ; SET LR7 LR11 ; SET LR4 CR0 ;;
SET LR8 CR0 ;;
{% if n == 1 %}
SET LR12 CR0 ; SET LR13 CR0 ;; INC LR12 128 ;;
{{ add_const('LR13', channels) }}
{% endif %}
{{ name }}_channel:
{% if n == 1 %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ; SET LR5 LR6 ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ cr.scratch_qf }}.L ; AGG.SUM.FIRST LR0 {{ cr.transpose_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ cr.scratch_qf }}.L ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ cr.scratch_qf }}.L ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ;;
{% else %}
SET LR0 CR0 ; SET LR5 LR6 ; SET LR12 CR0 ;;
SET LR13 CR0 ;; INC LR13 {{ n }} ;;
{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full if n == 128 else cr.transpose_ds ~ '.H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
INC LR8 1 ; INC LR4 1 ; INC LR7 {{ (out0_d1 + 63) // 64 }} ;;
{% if channels > 128 %}
{% if n == 1 %}
BLT.S LR4 LR12 {{ name }}_continue ;;
{% else %}
SET LR13 CR0 ;; INC LR13 128 ;;
BLT.S LR4 LR13 {{ name }}_continue ;;
{% endif %}
SET LR4 CR0 ; INC LR6 3 ;;
{{ name }}_continue:
{% endif %}
{% if n != 1 %}
SET LR13 CR0 ;; {{ add_const('LR13', channels) }}
{% endif %}
BLT.S LR8 LR13 {{ name }}_channel ;;
{{ add_const('LR10', n * k * 3) }} INC LR11 1 ;;
{% endif %}
{% endmacro %}
SET LR10 CR0 ; SET LR11 CR0 ;; INC LR10 {{ 8 + k }} ;;
SET LR14 CR0 ; SET LR15 CR0 ;;
transpose_batch:
{% if out0_d1 // 64 %}
SET LR9 CR0 ;;
transpose_full_group:
{{ transpose_group(64, 'full') }}
INC LR9 1 ; SET LR13 CR0 ;; INC LR13 {{ out0_d1 // 64 }} ;;
BLT.S LR9 LR13 transpose_full_group ;;
{% endif %}
{% if out0_d1 % 64 %}
{{ transpose_group(out0_d1 % 64, 'tail') }}
{% endif %}
{{ add_const('LR11', (channels - 1) * ((out0_d1 + 63) // 64)) }} INC LR15 1 ;;
SET LR13 CR0 ;; INC LR13 {{ out0_d0 }} ;;
BLT.S LR15 LR13 transpose_batch ;;
HALT ;;
{% endif %}
{% endif %}
