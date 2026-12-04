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
{% macro store(ds) %}
 SET LR1 CR0 ;; INC LR1 2 ; LD.MULT R0 LR1 {{ cr.epsilon }} ;;
 {{ scalar() }} ;;
 SET LR1 LR5 ;;
 INC LR1 {{ 32 + 2 * ((channels + 127) // 128) }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ADD LR1 LR1 LR12 ; SET LR10 CR0 ;;
 INC LR10 3 ; LD.MULT R0 LR10 {{ cr.epsilon }} ;;
 {{ scalar() }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ADD LR1 LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endmacro %}
{% macro setnum(reg, value) %}
 SET {{ reg }} CR0 ;;
 {% for i in range((value + 127) // 128) %}INC {{ reg }} {{ [128, value - i * 128] | min }} ;;{% endfor %}
{% endmacro %}
{% macro gather_save(ds) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR6 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ; SET LR10 LR6 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ADD LR10 LR10 LR12 ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR10 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 {# Gather the strided view into channel-lane rows. #}
 {{ setnum('LR6', 32 + 2 * ((channels + 127) // 128)) }}
 {{ setnum('LR13', channels) }}{{ setnum('LR14', rows % channels) }}{{ setnum('LR15', in0_d1) }}
 {{ setnum('LR11', 128) }}
 SET LR8 CR0 ; SET LR9 CR0 ;;
gather_row:
 SET LR4 CR0 ; SET LR5 CR0 ;;
 {{ setnum('LR10', in0_d0) }}
 gather_initial_mul:
 ADD LR5 LR5 LR9 ; DEC LR10 1 ;;
 BNE LR10 CR0 gather_initial_mul ;;
 ADD LR5 LR5 LR8 ;;
gather_initial_div:
 BLT.S LR5 LR13 gather_initial_done ;;
 SUB LR5 LR5 LR13 ; INC LR4 {{ (channels + 127) // 128 }} ; B gather_initial_div ;;
gather_initial_done:
 SET LR7 CR0 ;;
gather_chunk:
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR10 CR0 ;;
gather_element:
 BLT.S LR5 LR11 gather_low ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 SUB LR5 LR5 LR11 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR7 1 ; INC LR10 1 ;;
 ADD LR5 LR5 LR11 ; DEC LR4 1 ; B gather_advance ;;
gather_low:
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR7 1 ; INC LR10 1 ;;
gather_advance:
 {% set row_step = (rows // channels) * ((channels + 127) // 128) %}
 ADDBI LRD2 1 ; ADD LR5 LR5 LR14{% if row_step %} ; INC LR4 {{ [128, row_step] | min }}{% endif %} ;;
 {% for i in range(1, (row_step + 127) // 128) %}INC LR4 {{ [128, row_step - i * 128] | min }} ;;{% endfor %}
 BLT.S LR5 LR13 gather_div_done ;;
 SUB LR5 LR5 LR13 ; INC LR4 {{ (channels + 127) // 128 }} ;;
gather_div_done:
 BEQ LR7 LR13 gather_last ;;
 BLT.S LR10 LR11 gather_element ;;
 {{ gather_save(full) }}
 INC LR6 1 ; B gather_chunk ;;
gather_last:
 {{ gather_save(tail) }}
 INC LR6 1 ; INC LR9 1 ;;
 BLT.S LR9 LR15 gather_row ;;
 SET LR9 CR0 ; INC LR8 1 ;;
 {% if in0_d0 > 1 %}
 {{ setnum('LR10', in0_d0) }}
 BLT.S LR8 LR10 gather_row ;;
 {% endif %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 {{ cr.K }} ;;
 DEC LR13 1 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ;;
 SET LR1 LR5 ;;
 INC LR1 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ full }} ;;
sum_loop:
 ADD LR10 LR1 LR12 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
 BEQ LR5 LR6 sum_done ;;
 INC LR5 1 ; INC LR1 1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; B sum_loop ;;
sum_done:
 {{ average() }}{{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
center_loop:
 SET LR1 LR5 ;;
 INC LR1 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 LD.MULT R0 LR1 {{ cr.tmp }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;
  {{ scalar(first=true) }} ; ADD LR10 LR1 LR12 ;;
  LD.MULT R0 LR10 {{ cr.tmp }} ;;
  {{ scalar() }} ;;
 {% for slot in slots %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last and channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 center_full ;;
 {{ encode('LR9',2,tail) }}
 B variance_start ;;
 center_full:
 {{ encode('LR9',2) }}
  INC LR9 1 ; INC LR5 1 ; B center_loop ;;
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
  MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1{% endif %} ;;
  {% endfor %}
  BEQ LR5 LR6 variance_done ;;
  INC LR5 1 ; B variance_loop ;;
 variance_done:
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
 BLT.S LR2 LR12 row_loop ;;
 {# Transpose the channel-lane staging buffer into packed output rows. #}
 {% for piece in range(3) %}
 {{ setnum('LR11', rows * ((channels + 127) // 128)) }}
 SET LR12 CR0 ;;
 {% for _ in range(piece) %}ADD LR12 LR12 LR11 ;;{% endfor %}
 INC LR12 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 {{ setnum('LR10', out0_d1 * ((channels + 127) // 128)) }}
 {{ setnum('LR13', out0_d0) }}
 {{ setnum('LR14', 128) }}
 {{ setnum('LR15', channels) }}
 SET LR8 CR0 ; SET LR4 CR0 ;;
 {% set n = channels * ((rows + 127) // 128) %}
 {% set m = rows * ((channels + 127) // 128) %}
 {{ setnum('LR11', m) }}
 SET LR9 CR0 ;;
 {% if n <= m %}
 {% set factor = 3 if piece == 0 else piece - 1 %}
 {% for _ in range(factor) %}ADD LR9 LR9 LR11 ;;{% endfor %}
 {% else %}
 {% for _ in range(3) %}ADD LR9 LR9 LR11 ;;{% endfor %}
 {{ setnum('LR11', n) }}
 {% for _ in range(piece) %}ADD LR9 LR9 LR11 ;;{% endfor %}
 {% endif %}
 INC LR9 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 transpose_channel_{{ piece }}:
 SET LR11 LR12 ;;
 {% for block in range((rows + 127) // 128) %}
 SET LR5 LR11 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR6 CR0 ; SET LR7 CR0 ; SET LR0 CR0 ;; SET LR1 CR0 ;;
 {% if piece < 2 %}
 SET LR1 CR0 ;; INC LR1 {{ 2 + piece }} ; LD.MULT R0 LR1 {{ cr.epsilon }} ;; SET LR1 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 {% else %}
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 {% endif %}
 transpose_element_{{ piece }}_{{ block }}:
 SET LR0 CR0 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 MULT.EE LR4 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 1 ; INC LR7 1 ;;
 ADDBI LRD2 1 ;;
 ADD LR5 LR5 LR10 ; BLT.S LR6 LR13 transpose_batch_done_{{ piece }}_{{ block }} ;;
 SET LR6 CR0 ; INC LR11 {{ (channels + 127) // 128 }} ;; SET LR5 LR11 ;;
 transpose_batch_done_{{ piece }}_{{ block }}:
 {% if rows < 128 %}
 {{ setnum('LR0', rows) }}
 BLT.S LR7 LR0 transpose_element_{{ piece }}_{{ block }} ;;
 {% else %}
 BLT.S LR7 LR14 transpose_element_{{ piece }}_{{ block }} ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;; INC LR9 1 ;;
 {% endfor %}
 INC LR8 1 ; INC LR4 1 ;; BLT.S LR4 LR14 transpose_no_wrap_{{ piece }} ;;
 SET LR4 CR0 ; INC LR12 1 ;;
 transpose_no_wrap_{{ piece }}:
 BLT.S LR8 LR15 transpose_channel_{{ piece }} ;;
 {% endfor %}
 {% set n = channels * ((rows + 127) // 128) %}
 {% set m = rows * ((channels + 127) // 128) %}
 {{ setnum('LR4', m) }}
 SET LR5 LR4 ;; ADD LR4 LR4 LR4 ;; ADD LR4 LR4 LR5 ;;
 INC LR4 {{ 32 + 2 * ((channels + 127) // 128) }} ;;
 {{ setnum('LR6', channels * ((rows + 127) // 128)) }}
 {% if n <= m %}
 {{ setnum('LR5', 32 + 2 * ((channels + 127) // 128)) }}
 {{ setnum('LR8', m) }}
 ADD LR8 LR8 LR5 ;;
 {% else %}
 ADD LR5 LR4 LR6 ;;
 ADD LR8 LR5 LR6 ;;
 {% endif %}
 SET LR0 CR0 ; SET LR7 CR0 ;;
 combine_packed:
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 SET LR1 CR0 ;; INC LR1 2 ; LD.MULT R0 LR1 {{ cr.epsilon }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.epsilon }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
 INC LR4 1 ; INC LR5 1 ; INC LR7 1 ;; INC LR8 1 ;; BLT.S LR7 LR6 combine_packed ;;
 HALT ;;
