{% set iq = cr.qf_in0 ~ '.L' %}
{% set gq = iq %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set stage = cr.transpose_ds ~ '.H' %}
{% set s = cr.scratch_qf ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set k = (channels + 127) // 128 %}
{% set block_transpose = out0_d0 == 1 and rows == out0_d1 and rows == 128 and channels % 8 == 0 and channels == out0_d2 %}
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
MULT.EE LR11 CR1 0 LR14 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7
{%- endmacro %}
{% macro xgroup(first, last) -%}
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if first %}.FIRST{% endif %} ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% if last %}MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.transpose_ds }}.H {{ cr.tmp }} LR4 ; SET LR8 LR7 ; LD.MULT R0 LR7 {{ cr.weight }} ;;
{% else %}MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
{% endif %}
{%- endmacro %}
{% macro bias_step() -%}
LD.MULT R0 LR13 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.down_scale }} 0 LR0 {{ full }} {{ stage }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ stage }} {{ cr.tmp }} LR13 ;;
{%- endmacro %}
{% macro bias_up() -%}
LD.MULT R0 LR13 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ stage }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ stage }} {{ cr.tmp }} LR13 ;;
{%- endmacro %}
{% macro off_down() -%}
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.down_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR14 ;;
{%- endmacro %}
{% macro off_up() -%}
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR14 ;;
{%- endmacro %}
{% macro off_eps() -%}
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.epsilon }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR14 ;;
{%- endmacro %}
SET LR12 LR6 ;;
{% if false %}
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
SET LR6 {{ lr.M }} ; DEC LR1 2 ;;
DEC LR6 1 ;;
clear_output:
ACTIVATE.QUANTIZE identity {{ cr.transpose_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; BLT.S LR6 LR1 clear_output ;;
{% endif %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ; SET LR4 CR0 ;;
INC LR4 1 ;;
SET LR14 CR0 ;; INC LR14 {{ [0, [128, out0_d1] | min - 2] | max }} ;;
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
SET LR14 CR0 ;;
row_loop:
SET LR6 LR12 ;;
{% for i in range(5) %}{% if i %}INC LR6 1 ; {% endif %}LD.LUT {{ i }} CR0 LR6 ;;{% endfor %}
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
{% elif true %}
{% endif %}
SET LR5 LR2 ; LD.MULT.CYCLIC LR5 {{ cr.input_view }} LR3 ;;
{% for i in range(k) %}
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ gq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.input_view }} LR3{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
INC LR6 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.final_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ s }} {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 5 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ; SET LR5 LR2 ; LD.MULT R0 LR2 {{ cr.input_view }} ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR7 CR0 ;;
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
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ; SET LR8 LR7 ; LD.MULT R0 LR7 {{ cr.weight }} ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ; INC LR8 {{ k }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD ; INC LR7 1 ; SET LR8 LR5 ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.input_view }}{% endif %} ;;
{% endfor %}
SET LR2 LR5{% if rows > 1 %} ; BLT.S LR5 {{ lr.M }} row_loop{% endif %} ;;
HALT ;;
{% if false %}
{# Transpose staged normalized rows into the output's row-axis lanes. #}
SET LR7 CR0 ; SET LR14 CR0 ;; DEC LR7 1 ;;
{% for chunk in range(k) %}
SET LR4 CR0 ;;
{% set count = [128, channels - chunk * 128] | min %}
SET LR11 CR0 ;; INC LR11 {{ count if rows == 1 else count - 1 }} ;;
transpose_channel_{{ chunk }}:
{% if rows == 1 %}
SET LR6 CR0 ;;
{% set base = 256 + chunk %}
{% for z in range(base // 255) %}INC LR6 255 ;;{% endfor %}
{% if base % 255 %}INC LR6 {{ base % 255 }} ;;{% endif %}
LD.MULT R0 LR6 {{ cr.tmp }} ;;
transpose_single_{{ chunk }}:
MULT.EE LR4 CR1 0 LR14 {{ full }} {{ cr.qf_weight }}.L ; AGG.SUM.FIRST LR14 {{ cr.transpose_ds }}.L ; INC LR4 1 ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; BLT.S LR4 LR11 transpose_single_{{ chunk }} ;;
{% else %}
{% for group in range((rows + 63) // 64) %}
SET LR6 CR0 ;;
{% set base = 256 + chunk + group * 64 * k %}
{% for z in range(base // 255) %}INC LR6 255 ;;{% endfor %}
{% if base % 255 %}INC LR6 {{ base % 255 }} ;;{% endif %}
SET LR8 CR0 ; SET LR13 CR0 ;; INC LR13 {{ [64, rows - group * 64] | min - 2 }} ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ;;
{% if group % 2 %}ADDBI LRD2 64 ;;{% endif %}
MULT.EE LR4 CR1 0 LR14 {{ full }} {{ cr.qf_weight }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 {{ k }} ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
transpose_lane_{{ chunk }}_{{ group }}:
MULT.EE LR4 CR1 0 LR14 {{ full }} {{ cr.qf_weight }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR6 {{ k }} ; INC LR8 1 ; LD.MULT R0 LR6 {{ cr.tmp }} ; BLT.S LR8 LR13 transpose_lane_{{ chunk }}_{{ group }} ;;
{% if group % 2 or loop.last %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;{% endif %}
{% endfor %}
INC LR4 1 ; BLT.S LR4 LR11 transpose_channel_{{ chunk }} ;;
{% endif %}
{% endfor %}
HALT ;;
{% endif %}
{% if false %}
SET LR13 LR11 ;;
{% for i in range(5) %}{% if i %}INC LR13 1 ; {% endif %}LD.LUT {{ i }} CR0 LR13 ;;{% endfor %}
SET LR13 CR0 ;;
INC LR13 100 ;;
SET LR14 CR0 ;;
INC LR14 102 ;;
SET LR1 CR0 ;;
INC LR1 {{ k }} ;;
{# kept isa:scratch-roundtrip: residual hi/lo planes are stored to scratch and reloaded between chained multiplies; fp8 precision requires the split, no ACC-resident form exists #}
chunk_loop:
LD.MULT R0 LR5 {{ cr.input_view }} ;;
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ gq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
ACTIVATE.QUANTIZE reciprocal {{ full }} {{ s }} {{ cr.tmp }} LR13 ;;
SET LR6 CR0 ;;
INC LR6 101 ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
{{ xgroup(true, false) }}
{{ xgroup(false, false) }}
{{ xgroup(false, false) }}
{{ xgroup(false, true) }}
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.transpose_ds }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ cr.transpose_ds }}.H {{ cr.tmp }} LR14 ;;
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.transpose_ds }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR13 {{ cr.tmp }} ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.down_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ cr.transpose_ds }}.H {{ cr.tmp }} LR14 ;;
LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR3 ; INC LR8 {{ k }} ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.transpose_ds }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.transpose_ds }}.H ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR14 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.transpose_ds }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR13 {{ cr.tmp }} ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.down_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ cr.transpose_ds }}.H {{ cr.tmp }} LR4 ; LD.MULT R0 LR7 {{ cr.weight }} ; SET LR8 LR7 ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ; INC LR8 {{ k }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.transpose_ds }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.transpose_ds }}.H ; ACC.ADD ; INC LR7 1 ;;
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.ADD ;;
ADD LR8 LR5 LR10 ;;
SET LR6 LR8 ;;
SET LR13 CR0 ;;
INC LR13 100 ;;
ACTIVATE.QUANTIZE reciprocal {{ full }} {{ s }} {{ cr.tmp }} LR13 ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.SUB ; ADD LR8 LR8 LR15 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.SUB ; ADD LR8 LR8 LR15 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.SUB ; ADD LR8 LR8 LR15 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR8 ;;
{% for b in range(5) %}{{ bias_step() }}
{% endfor %}
{% for b in range(16) %}{{ bias_step() }}{{ bias_up() }}{{ bias_up() }}{{ bias_up() }}{% endfor %}
SET LR14 CR0 ; LD.MULT R0 LR14 {{ cr.epsilon }} ;;
MULT.VE LR0 {{ cr.down_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ;;
INC LR14 103 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR14 ;;
{{ off_down() }}{{ off_up() }}{{ off_down() }}{{ off_up() }}{{ off_up() }}
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR14 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ;;
LD.MULT R0 LR13 {{ cr.tmp }} ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ stage }} ; ACC.ADD ;;
LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ s }} ; ACC.SUB ; SET LR2 LR5 ;;
ACTIVATE.QUANTIZE identity {{ tail }} {{ s }} {{ cr.tmp }} LR14 ;;
LD.MULT R0 LR14 {{ cr.tmp }} ; SET LR8 CR0 ;;
{% if out0_d0 == 1 %}
SET LR6 LR5 ;;
{% if rows > 1 %}
SET LR14 CR0 ;; INC LR14 {{ k }} ;;
unpack_divide:
BLT.S LR6 LR14 unpack_divided ;;
SUB LR6 LR6 LR14 ; INC LR8 1 ; B unpack_divide ;;
unpack_divided:
{% endif %}
{% for i in range(5) %}ADD LR6 LR6 LR6{% if not loop.last %} ;;{% endif %}{% endfor %} ;;
{% if rows > 1 %}
SET LR14 LR6 ; SET LR6 LR8 ; SET LR10 CR0 ;;
{% for bit in range(32) %}
{% if (out0_d1 // (2 ** bit)) % 2 %}ADD LR6 LR6 LR14 ;;{% endif %}
{% if not loop.last %}ADD LR14 LR14 LR14 ;;{% endif %}
{% endfor %}
{% for bit in range(31, -1, -1) %}
ADD LR10 LR10 LR10 ;;
{% if (out0_d1 // (2 ** bit)) % 2 %}INC LR10 1 ;;{% endif %}
{% endfor %}
SUB LR6 LR6 LR10 ; SET LR8 CR0 ;;
{% else %}
DEC LR6 1 ; DEC LR8 1 ;;
{% endif %}
{% if rows > 1 %}DEC LR8 1 ;;{% endif %}
{% for i in range(32) %}
MULT.EE LR8 CR1 0 LR0 {{ full }} {{ s }} ; AGG.SUM.FIRST LR8 {{ cr.transpose_ds }}.L ; INC LR8 1 ;;
{% endfor %}
SET LR6 LR5 ; SET LR8 CR0 ; SET LR14 CR0 ;;
{% for power in [16, 8, 4] %}
SET LR14 CR0 ;; INC LR14 {{ power }} ;;
BLT.S LR6 LR14 output_div_{{ power }} ;;
SUB LR6 LR6 LR14 ; INC LR8 {{ power // 4 }} ;;
output_div_{{ power }}:
{% endfor %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% if rows > 1 %}SET LR10 CR0 ;; INC LR10 128 ;;{% endif %}
SET LR14 CR0 ;; INC LR14 102 ;;
{% endif %}
INC LR5 1 ; DEC LR1 1 ; BNE LR1 CR1 chunk_loop ;;
SET LR2 LR5{% if rows > 1 %} ; BLT.S LR5 {{ lr.M }} row_loop{% endif %} ;;
HALT ;;
{% endif %}
{% if false %}
{# Transpose staged rows (scratch at 128) to outer layout via EE+AGG.SUM #}
SET LR0 CR0 ; SET LR5 CR0 ;; INC LR5 128 ;;
SET LR11 CR0 ;;
{% for chunk in range(k) %}
{% set chan_count = [128, channels - chunk * 128] | min %}
{% for batch in range((rows + 127) // 128) %}
{% set rcount = [128, rows - batch * 128] | min %}
SET LR12 CR0 ;;{% if batch * 128 * k %} INC LR12 {{ batch * 128 * k }} ;;{% endif %} SET LR9 CR0 ;;
INC LR9 {{ rcount }} ; SET LR8 CR0 ;; INC LR8 {{ chan_count }} ;;
SET LR10 CR0 ;;
tchan_{{ chunk }}_{{ batch }}:
MULT.EE LR10 CR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ;;
{% for plane in range(3) %}
SET LR14 CR0 ;;
ADD LR14 LR14 LR12 ;;
INC LR14 {{ 128 + chunk }} ;;
{% for p in range(plane) %}ADD LR14 LR14 LR15 ;;{% endfor %}
SET LR13 CR0 ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
MULT.EE LR10 {{ cr.down_scale }} 0 LR0 {{ full }} {{ s }} ; AGG.SUM LR13 {{ cr.transpose_ds }}.L ; INC LR14 {{ k }} ;;
INC LR13 1 ;;
{% if rcount > 1 %}
LD.MULT R0 LR14 {{ cr.tmp }} ;;
trow_{{ chunk }}_{{ batch }}_{{ plane }}:
MULT.EE LR10 {{ cr.down_scale }} 0 LR0 {{ full }} {{ s }} ; AGG.SUM LR13 {{ cr.transpose_ds }}.L ; INC LR14 {{ k }} ;;
INC LR13 1 ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
BLT.S LR13 LR9 trow_{{ chunk }}_{{ batch }}_{{ plane }} ;;
{% endif %}
{% endfor %}
{% if rcount < 128 %}
SET LR4 CR0 ;; INC LR4 {{ rcount }} ;;
zrow_{{ chunk }}_{{ batch }}:
MULT.EE LR10 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.transpose_ds }}.L ;;
INC LR4 1 ;;
BLT.S LR4 LR5 zrow_{{ chunk }}_{{ batch }} ;;
{% endif %}
{% set store_ds = (cr.transpose_ds ~ '.L') if rcount == 1 else full %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
INC LR11 1 ; INC LR10 1 ;;
BLT.S LR10 LR8 tchan_{{ chunk }}_{{ batch }} ;;
{% endfor %}
{% endfor %}
HALT ;;
{% if false %}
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
{% endif %}
{% if false %}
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
HALT ;;
{% if false %}
{# Pack eight high components into a channel-major 8x16 tile. Keep the
   fine residual in its original plane and add it after assembling each row. #}
SET LR0 CR0 ; SET LR1 CR0 ;; DEC LR1 1 ;;
{% macro transpose_block(chunk) %}
SET LR9 CR0 ;;
block_group_{{ chunk }}:
SET LR8 CR0 ; SET LR6 CR0 ;;
INC LR6 {{ 8 + k + chunk }} ;;
block_pack_{{ chunk }}:
SET LR2 LR10 ; SET LR3 LR11 ; SET LR4 LR12 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
SET LR5 LR13 ; ADDB LRD2 LR9 ; SET LR7 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ stage }} ; ACC.RESHAPE LRD2 LRD4 0 ; INC LR6 {{ k }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; DEC LR7 14 ;;
block_pack_row_{{ chunk }}:
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ stage }} ; ACC.RESHAPE LRD2 LRD4 0 ; ADDBI LRD4 1 ; INC LR6 {{ k }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR7 1 ; BNE LR7 LR0 block_pack_row_{{ chunk }} ;;
INC LR7 {{ rows // 16 - 2 }} ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ stage }} {{ cr.tmp }} LR8 ;;
INC LR8 1 ; BLT.S LR8 LR7 block_pack_{{ chunk }} ;;
SET LR14 CR0 ; SET LR7 LR9 ;;
block_channel_{{ chunk }}:
SET LR2 LR10 ; SET LR3 LR11 ; SET LR4 LR10 ;;
SET LR5 LR11 ; ADDB LRD2 LR14 ; SET LR6 CR0 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
{% for tile in range(rows // 16) %}
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ stage }} ; ACC.RESHAPE LRD2 LRD4 0{% if tile %} ; ADDBI LRD2 -8 ; ADDBI LRD4 8{% endif %} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ stage }} ; ACC.RESHAPE LRD2 LRD4 0 ; ADDBI LRD2 8 ; ADDBI LRD4 8{% if not loop.last %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
SET LR8 CR0 ; SET LR6 {{ lr.M }} ; DEC LR0 2 ;;
DEC LR8 129 ; INC LR6 {{ 8 + k + chunk }} ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
block_residual_{{ chunk }}:
MULT.EE LR7 CR1 0 LR0 {{ full }} {{ stage }} ; AGG.SUM LR8 {{ cr.transpose_ds }}.L ; INC LR6 {{ k }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR8 1 ; BLT.S LR8 LR0 block_residual_{{ chunk }} ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR0 CR0 ;;
SET LR8 CR0 ;; INC LR8 112 ;;
INC LR14 16 ; INC LR7 1 ; BLT.S LR14 LR8 block_channel_{{ chunk }} ;;
SET LR8 CR0 ;; INC LR8 {{ [128, channels - chunk * 128] | min - 8 }} ;;
INC LR9 8 ; BLT.S LR9 LR8 block_group_{{ chunk }} ;;
{% endmacro %}
{% for chunk in range(k) %}
{{ transpose_block(chunk) }}
{% endfor %}
HALT ;;
{% elif true %}
{# Transpose staged row-major results to the requested row-lane layout. #}
SET LR10 CR0 ; SET LR11 CR0 ; SET LR0 CR0 ;;
SET LR14 CR0 ;; INC LR14 {{ [0, [128, out0_d1] | min - 2] | max }} ;;
{% for chunk in range(k) %}
SET LR7 CR0 ;;
transpose_channel_{{ chunk }}:
SET LR6 LR10 ; SET LR8 CR0 ;;
INC LR6 {{ 8 + k }} ; DEC LR8 1 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
transpose_row_{{ chunk }}:
MULT.EE LR7 CR1 0 LR0 {{ full }} {{ stage }} ; AGG.SUM.FIRST LR8 {{ cr.transpose_ds }}.L ; INC LR6 {{ k }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR8 1 ; BLT.S LR8 {{ lr.out_tail }} transpose_row_{{ chunk }} ;;
SET LR6 LR10 ; SET LR8 CR0 ;;
INC LR6 {{ 8 + k }} ; DEC LR8 1 ;;
ADD LR6 LR6 {{ lr.M }} ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
transpose_residual_{{ chunk }}:
MULT.EE LR7 CR1 0 LR0 {{ full }} {{ stage }} ; AGG.SUM LR8 {{ cr.transpose_ds }}.L ; INC LR6 {{ k }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR8 1 ; BLT.S LR8 {{ lr.out_tail }} transpose_residual_{{ chunk }} ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR7 1 ;;
INC LR11 {{ (out0_d1 + 127) // 128 }} ;;
SET LR9 CR0 ;; INC LR9 {{ [128, channels - chunk * 128] | min }} ;;
BLT.S LR7 LR9 transpose_channel_{{ chunk }} ;;
INC LR10 1 ;;
{% endfor %}
HALT ;;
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
{% endif %}
{% endif %}
