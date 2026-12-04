{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro at(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro scalar(op='ADD',first=false,imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro mac(slot,first=false) %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% set slots = ['LR0','LR3','LR4'] %}
{% macro load_parts(n,count=3) %}
 {{ at('LR1',n) }}
 {% for slot in slots[:count] %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }}{% if not loop.first %} ; INC LR1 1{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro encode(reg,pieces,ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% endfor %}
{% endmacro %}
{% macro save(n,pieces=2) %}
 {{ at('LR1',n) }}{{ encode('LR1',pieces) }}
{% endmacro %}
{% macro average() %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro load_input() %}
 SUB LR1 LR5 LR2 ;;
 INC LR1 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 {% for i in range(3 * ((channels + 127) // 128)) %}INC LR1 128 ;;{% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
{% endmacro %}
{% macro store(ds) %}
 SUB LR1 LR5 LR12 ;;
 {% for i in range((channels + 127) // 128) %}INC LR1 128 ;;{% endfor %}
 INC LR1 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
 {% for i in range((channels + 127) // 128) %}INC LR1 128 ;;{% endfor %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
 {% for i in range((channels + 127) // 128) %}INC LR1 128 ;;{% endfor %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endmacro %}
 SET LR0 LR11 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.tmp }} LR0 ;;{% endfor %}
tile_start:
 SET LR12 LR2 ;;
 {% for i in range((channels + 127) // 128) %}INC LR12 128 ;;{% endfor %}
 SET LR0 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 {{ cr.K }} ;;
 DEC LR13 1 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 {# Materialize this logical row from the recorded transposed storage view. #}
 SET LR8 CR0 ; SET LR6 LR2 ;;
gather_divide_row:
 BLT.S LR6 {{ cr.K }} gather_row_ready ;;
 SUB LR6 LR6 {{ cr.K }} ; INC LR8 1 ; B gather_divide_row ;;
gather_row_ready:
 SET LR9 CR0 ; SET LR14 CR0 ;;
 INC LR14 128 ;;
gather_divide_lane:
 BLT.S LR8 LR14 gather_lane_ready ;;
 SUB LR8 LR8 LR14 ; INC LR9 1 ; B gather_divide_lane ;;
gather_lane_ready:
 SET LR6 CR0 ; SET LR7 {{ cr.K }} ; SET LR10 LR9 ;;
 SET LR11 LR8 ;;
 INC LR6 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 {% for i in range(3 * ((channels + 127) // 128)) %}INC LR6 128 ;;{% endfor %}
gather_chunk:
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR4 CR0 ; SET LR5 CR0 ; INC LR3 128 ;;
 LD.MULT R0 LR10 {{ cr.in0 }} ;;
gather_value:
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; DEC LR3 1 ; INC LR10 {{ rows // 128 }} ;;
 ADDBI LRD4 1 ; INC LR11 {{ rows % 128 }} ; BEQ LR3 CR0 gather_done ;;
 BLT.S LR11 LR14 gather_no_carry ;;
 SUB LR11 LR11 LR14 ; INC LR10 1 ;;
gather_no_carry:
 LD.MULT R0 LR10 {{ cr.in0 }} ; B gather_value ;;
gather_done:
 {# Carry the final advance into the next chunk without an out-of-bounds prefetch. #}
 BLT.S LR11 LR14 gather_final_no_carry ;;
 SUB LR11 LR11 LR14 ; INC LR10 1 ;;
gather_final_no_carry:
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR6 ; DEC LR7 1 ;;
 INC LR6 1 ;;
 BNE LR7 CR0 gather_chunk ;;
 SET LR0 CR0 ; SET LR14 CR0 ; SET LR3 CR0 ;;
 INC LR14 9 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ;;
 {{ load_input() }}
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
sum_loop:
 {{ load_input() }}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ;;
 BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 {{ load_input() }}
 MULT.VE LR0 CR1 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {{ average() }}{{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
center_loop:
 {{ load_input() }}
 {% if channels % 128 == 0 %}INC LR7 2 ;;{% endif %}
 {{ scalar(first=true,fmt=iq) }} ;;
 {% for slot in slots %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last and channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 center_full ;;
 {{ encode('LR9',2,tail) }}
 B variance_start ;;
 center_full:
 {{ encode('LR9',2) }}
 INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% endif %}
variance_start:
 SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;
 variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% endfor %}
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {# Store variance and its residual while keeping the rsqrt seed resident. #}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR1 CR1 ;;
 LD.MULT R0 LR1 {{ cr.epsilon }} ;;
 {{ scalar(first=true) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ;;
 {{ mac('LR4') | replace('ACC.ADD','ACC.SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0',true) }} ;;
 {# Halve the relative correction, then add the seed. #}
 {{ encode('LR1',1) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar(first=true,imm=cr.half) }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
 {{ encode('LR1',2) }}
 {{ reset_chunks() }}
 SET LR11 CR0 ;;
 {{ load_parts(0,2) }}
output_loop:
 SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
 {% for i in range(3) %}
 {{ mac('LR0',loop.first) }}{% if loop.last %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% if i < 2 %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR10 {{ cr.K }} ;;{% endif %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R1 LR14 {{ cr.tmp }} ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 {% for i in range(2) %}
 {% for reg in ['R1','R0'] %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {% for i in range(3) %}
 {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% else %}
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; BLT.S LR5 LR6 output_loop ;;
 {% endif %}
row_next:
 ADD LR2 LR6 CR1 ;;
 BGE.S LR2 {{ cr.M }} transpose_begin ;;
 BLT.S LR2 LR12 row_loop ;;
 {# Transpose staged channel vectors to spatial-lane output. #}
transpose_begin:
 SET LR4 LR2 ; SET LR8 CR0 ; SET LR11 CR0 ;;
 SET LR5 CR0 ;;
 SET LR6 CR0 ; SET LR14 CR0 ; SET LR10 CR0 ;;
 {# Recompute the tile index; LR6 addresses output rows. #}
 {% for i in range((channels + 127) // 128) %}INC LR10 128 ;;{% endfor %}
 SUB LR9 LR12 LR10 ;;
tile_index_again:
 BEQ LR9 CR0 tile_index_ready ;;
 SUB LR9 LR9 LR10 ; INC LR6 1 ; B tile_index_again ;;
tile_index_ready:
 SET LR10 CR0 ;;
 INC LR10 128 ;;
 {% for i in range((channels + 127) // 128) %}INC LR14 {{ [128, channels - i * 128] | min }} ;;{% endfor %}
transpose_channel:
 SET LR9 LR11 ;;
 INC LR9 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 SET LR12 CR0 ;;
 {% if rows % 128 %}
 BNE LR4 {{ cr.M }} transpose_full ;;
 INC LR12 {{ rows % 128 }} ; B transpose_row ;;
transpose_full:
 {% endif %}
 INC LR12 128 ;;
transpose_row:
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR7 CR0 ; SET LR15 LR9 ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
transpose_gather:
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR9 LR9 {{ cr.K }} ; DEC LR12 1 ; INC LR7 1 ;;
 ADDBI LRD2 1 ; BEQ LR12 CR0 transpose_combine ;;
 BLT.S LR7 LR10 transpose_gather ;;
transpose_combine:
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; SET LR1 CR1 ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR9 LR15 ;;
 {% for i in range((channels + 127) // 128) %}INC LR9 128 ;;{% endfor %}
transpose_correction:
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR9 LR9 {{ cr.K }} ; DEC LR7 1 ;;
 ADDBI LRD2 1 ; BNE LR7 CR0 transpose_correction ;;
 SET LR1 CR1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
 INC LR1 2 ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR9 LR15 ; SET LR7 CR0 ;;
 {% for i in range(2 * ((channels + 127) // 128)) %}INC LR9 128 ;;{% endfor %}
 {% if rows % 128 %}
 BNE LR4 {{ cr.M }} third_full ;;
 INC LR7 {{ rows % 128 }} ; B third_gather ;;
third_full:
 {% endif %}
 INC LR7 128 ;;
third_gather:
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR9 LR9 {{ cr.K }} ; DEC LR7 1 ;;
 ADDBI LRD2 1 ; BNE LR7 CR0 third_gather ;;
 SET LR1 CR0 ;;
 INC LR1 2 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 INC LR6 {{ (out0_d1 + 127) // 128 }} ;;
 INC LR8 1 ; INC LR5 1 ;;
 BLT.S LR8 LR14 transpose_next ;;
 BEQ LR4 {{ cr.M }} all_done ;;
 SET LR2 LR4 ; B tile_start ;;
all_done:
 HALT ;;
transpose_next:
 SET LR3 CR0 ;;
 INC LR3 128 ;;
 BLT.S LR5 LR3 transpose_channel ;;
 SET LR5 CR0 ; INC LR11 1 ; B transpose_channel ;;
