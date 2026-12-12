{% set iq = cr.qf_in0 ~ '.L' %}
{% set gq = iq %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set k = (channels + 127) // 128 %}
{% set tiled = in0_d1 % 128 == 0 and channels % 128 == 0 and channels <= 512 %}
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
SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ; SET LR4 CR0 ;;
INC LR4 1 ;;
{% if in0_d1 > 1 %}SET LR10 CR0 ; SET LR11 CR0 ;;{% endif %}
{% if tiled %}
{# Read each packed input row once per eight tokens. Store 8x16 microtiles,
   then assemble contiguous channel chunks for the existing RMS arithmetic. #}
tile_loop:
SET LR9 LR2 ; SET LR13 LR10 ; SET LR14 CR0 ;;
SET LR5 CR0 ; SET LR7 CR0 ;;
{{ indices('LR0', 'LR1') }} ; INC LR5 {{ 8 + k }} ;;
ADDB LRD0 LR11 ; INC LR7 {{ channels // 16 }} ;;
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
SET LR0 CR0 ; SET LR1 CR0 ;;
SET LR2 LR9 ; SET LR3 CR0 ;; INC LR3 128 ;;
{% elif in0_d1 == 1 or in0_d1 == 64 %}
{% if in0_d1 == 64 %}SET LR8 LR2 ;;{% endif %}
SET LR13 CR0 ; SET LR14 CR0 ; SET LR9 {% if in0_d1 == 64 %}LR11{% else %}CR0{% endif %} ;; SET LR4 CR0 ;;
{% for i in range(k) %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ;;
{% set pairs = ([128, channels - i * 128] | min + 1) // 2 %}
{# Pipeline all but the last packed pair, avoiding an out-of-bounds prefetch. #}
SET LR10 CR0 ;;{% if pairs > 1 %} INC LR10 {{ pairs - 1 }} ;;{% endif %}
SET LR14 LR9 ;; INC LR14 {{ 64 if in0_d1 == 64 else 1 }} ;;
LD.MULT R0 LR13 {{ cr.input_view }} ;;
{% if pairs > 1 %}
gather_{{ i }}:
MULT.EE LR9 {{ cr.input_scale }} 0 LR4 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ;;
MULT.EE LR14 {{ cr.input_scale }} 0 LR4 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR13 1 ; LD.MULT R0 LR13 {{ cr.input_view }} ; DEC LR10 1 ;;
ADDBI LRD2 1 ; BNE LR10 CR0 gather_{{ i }} ;;
{% endif %}
MULT.EE LR9 {{ cr.input_scale }} 0 LR4 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ;;
MULT.EE LR14 {{ cr.input_scale }} 0 LR4 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR13 1 ;;
SET LR5 CR0 ;; INC LR5 {{ 8 + i }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.tmp }} LR5 ;;
{% endfor %}
SET LR2 {% if in0_d1 == 64 %}LR8{% else %}CR0{% endif %} ; SET LR3 CR0 ; INC LR4 1 ;; INC LR3 128 ;;
{% elif in0_d1 % 128 == 0 %}
SET LR9 LR2 ; SET LR13 LR10 ; SET LR14 CR0 ;;
{% for i in range(k) %}
{% set n = [128, channels - i * 128] | min %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR13 {{ cr.input_view }} ;;
{# Peel the endpoints so the pipelined loads never leave the chunk. #}
{% if n > 1 %}
{{ gather_lane() }} ; INC LR13 {{ in0_d1 // 128 }} ; LD.MULT R0 LR13 {{ cr.input_view }}{% if n > 3 %} ; INC LR6 {{ n - 3 }}{% endif %} ;;
{% if n > 2 %}
gather_rows_{{ i }}:
{{ gather_lane() }} ; ADDBI LRD2 1 ; INC LR13 {{ in0_d1 // 128 }} ; LD.MULT R0 LR13 {{ cr.input_view }}{% if n > 3 %} ; DEC LR6 1 ; BNE LR6 CR0 gather_rows_{{ i }}{% endif %} ;;
{% endif %}
{% endif %}
{{ gather_lane() }}{% if n > 1 %} ; ADDBI LRD2 1{% endif %} ; INC LR13 {{ in0_d1 // 128 }} ; SET LR5 CR0 ;;
INC LR5 {{ 8 + i }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ gq }} {{ cr.tmp }} LR5 ;;
{% endfor %}
SET LR2 LR9 ; SET LR3 CR0 ;; INC LR3 128 ;;
{% endif %}
SET LR5 {% if in0_d1 == 1 or in0_d1 == 64 or in0_d1 % 128 == 0 %}CR0{% else %}LR2{% endif %} ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
{% for i in range(k) %}
{% if (in0_d1 == 1 or in0_d1 == 64 or in0_d1 % 128 == 0) and loop.first %}INC LR5 8 ;{% endif %} LD.MULT.CYCLIC LR5 {{ cr.tmp if in0_d1 == 1 or in0_d1 == 64 or in0_d1 % 128 == 0 else cr.input_view }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ gq if in0_d1 == 1 or in0_d1 == 64 or in0_d1 % 128 == 0 else iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
DEC LR8 2 ; LD.MULT R0 LR12 CR0 ;;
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
{% if in0_d1 == 1 or in0_d1 == 64 or in0_d1 % 128 == 0 %}INC LR8 {{ 3 if loop.first else 9 - k }}{% if not loop.first %} ; INC LR5 1{% endif %} ; LD.MULT R0 LR8 {{ cr.tmp }}{% else %}{% if not loop.first %}INC LR5 1 ; {% endif %}LD.MULT R0 LR5 {{ cr.input_view }}{% endif %} ;;
MULT.VE LR0 {{ 'CR1' if in0_d1 == 1 or in0_d1 == 64 or in0_d1 % 128 == 0 else cr.input_scale }} 0 LR0 {{ full }} {{ gq if in0_d1 == 1 or in0_d1 == 64 or in0_d1 % 128 == 0 else iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; SET LR8 LR7 ;;
INC LR8 {{ k }} ; LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endfor %}
INC LR5 1 ;; SET LR2 LR5{% if in0_d1 > 1 and in0_d1 % 128 == 0 %} ; SET LR8 CR0{% endif %} ;;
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
{% elif in0_d1 > 1 and in0_d1 % 128 == 0 %}
INC LR11 1 ; INC LR8 128 ;; BLT.S LR11 LR8 no_row_carry ;;
SET LR11 CR0 ; INC LR10 1 ;;
no_row_carry:
{% elif in0_d1 == 64 %}
INC LR11 1 ;;
{% endif %}
{% if not tiled %}BLT.S LR2 {{ lr.M }} row_loop ;;{% endif %}
HALT ;;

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
{{ name }}_gather:
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ cr.scratch_qf }}.L ; AGG.SUM.FIRST LR0 {{ cr.transpose_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ cr.scratch_qf }}.L ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.EE LR4 {{ cr.final_scale }} 0 LR14 {{ full }} {{ cr.scratch_qf }}.L ; AGG.SUM LR0 {{ cr.transpose_ds }}.L ; INC LR0 1 ; INC LR12 1 ;;
INC LR5 {{ 3 * k - 2 }} ; BLT.S LR12 LR13 {{ name }}_gather ;;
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
