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
 {% if channels != 384 %}MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;{% endif %}
 {% if channels != 384 %}MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;{% endif %}
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
 {% macro store(ds) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR5 ;;
 {% endmacro %}
 {% if false %}
 {# Transpose the handed channel-major layout into output rows in input format. #}
 SET LR9 CR0 ;;
 {% set blocks = (in0_d1 + 127) // 128 %}
 {# Keep the physical channel-plane span in LR12 during the gather. #}
 SET LR12 CR0 ;;
 {% for bit in range(31,-1,-1) %}
 ADD LR12 LR12 LR12 ;;
 {% if ((in0_d2 * blocks) // (2 ** bit)) % 2 %}INC LR12 1 ;;{% endif %}
 {% endfor %}
 {% for b in range(out0_d0) %}
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;; SET LR14 CR0 ; SET LR15 CR0 ;;
 {% for _ in range((b * in0_d2 * ((in0_d1 + 127) // 128)) // 255) %}INC LR8 255 ;;{% endfor %}
 {% if (b * in0_d2 * ((in0_d1 + 127) // 128)) % 255 %}INC LR8 {{ (b * in0_d2 * ((in0_d1 + 127) // 128)) % 255 }} ;;{% endif %}
 {% for _ in range(out0_d1 // 255) %}INC LR11 255 ;;{% endfor %}
 {% if out0_d1 % 255 %}INC LR11 {{ out0_d1 % 255 }} ;;{% endif %}
 {% macro advance(b,chunk,suffix) %}
 {% set blocks = (in0_d1 + 127) // 128 %}
 {% set rem = in0_d1 % in0_d2 %}
 {% if in0_d1 == 1500 and in0_d2 == 384 and suffix == 'inner' %}
 ADDBI LRD2 1 ; INC LR6 255 ; DEC LR4 255 ;;
 INC LR6 93 ; DEC LR4 177 ; SET LR13 CR0 ;;
 INC LR7 3 ;;
 INC LR13 255 ;;
 INC LR13 129 ;;
 BLT.S LR6 LR13 gather_no_col_wrap_{{ b }}_{{ chunk }}_{{ suffix }} ;;
 DEC LR6 255 ;;
 DEC LR6 129 ; INC LR7 1 ; B gather_col_done_{{ b }}_{{ chunk }}_{{ suffix }} ;;
 gather_no_col_wrap_{{ b }}_{{ chunk }}_{{ suffix }}:
 ADD LR4 LR4 LR12 ;;
 gather_col_done_{{ b }}_{{ chunk }}_{{ suffix }}:
 SET LR13 CR0 ;;
 INC LR13 128 ;;
 BLT.S LR7 LR13 gather_no_lane_wrap_{{ b }}_{{ chunk }}_{{ suffix }} ;;
 DEC LR7 128 ; INC LR4 1 ;;
 gather_no_lane_wrap_{{ b }}_{{ chunk }}_{{ suffix }}:
 {% else %}
 {% for _ in range(rem // 255) %}INC LR6 255 ;;{% endfor %}
 {% if rem % 255 %}INC LR6 {{ rem % 255 }} ;;{% endif %}
 {% for _ in range(((in0_d2 - rem) * blocks) // 255) %}DEC LR4 255 ;;{% endfor %}
 {% if ((in0_d2 - rem) * blocks) % 255 %}DEC LR4 {{ ((in0_d2 - rem) * blocks) % 255 }} ;;{% endif %}
 INC LR7 {{ in0_d1 // in0_d2 }} ; SET LR13 CR0 ;;
 {% for _ in range(in0_d2 // 255) %}INC LR13 255 ;;{% endfor %}
 {% if in0_d2 % 255 %}INC LR13 {{ in0_d2 % 255 }} ;;{% endif %}
 BLT.S LR6 LR13 gather_no_col_wrap_{{ b }}_{{ chunk }}_{{ suffix }} ;;
 {% for _ in range(in0_d2 // 255) %}DEC LR6 255 ;;{% endfor %}
 {% if in0_d2 % 255 %}DEC LR6 {{ in0_d2 % 255 }} ;;{% endif %}
 INC LR7 1 ; B gather_col_done_{{ b }}_{{ chunk }}_{{ suffix }} ;;
 gather_no_col_wrap_{{ b }}_{{ chunk }}_{{ suffix }}:
 ADD LR4 LR4 LR12 ;;
 gather_col_done_{{ b }}_{{ chunk }}_{{ suffix }}:
 SET LR13 CR0 ;; INC LR13 128 ;;
 BLT.S LR7 LR13 gather_no_lane_wrap_{{ b }}_{{ chunk }}_{{ suffix }} ;;
 DEC LR7 128 ; INC LR4 1 ;;
  gather_no_lane_wrap_{{ b }}_{{ chunk }}_{{ suffix }}:
 {% endif %}
 {% endmacro %}
 gather_row_{{ b }}:
 SET LR4 LR8 ; SET LR6 LR14 ; SET LR7 LR15 ;;
 {% for chunk in range((channels + 127) // 128) %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 INC LR10 {{ ([128, channels - chunk * 128] | min) - 1 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 gather_{{ b }}_{{ chunk }}:
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; DEC LR10 1 ;;
  {% if not (in0_d1 == 1500 and in0_d2 == 384) %}ADDBI LRD2 1 ;;{% endif %}
 {# Advance a channel in the original contiguous storage, then map to its physical layout. #}
 {{ advance(b,chunk,'inner') }}
 LD.MULT R0 LR4 {{ cr.in0 }} ; BNE LR10 CR0 gather_{{ b }}_{{ chunk }} ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ;;
 ACTIVATE.QUANTIZE identity {{ tail if chunk == (channels + 127) // 128 - 1 and channels % 128 else full }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 1 ;;
 {% if not loop.last %}{{ advance(b,chunk,'between') }}{% endif %}
 {% endfor %}
 INC LR14 1 ; INC LR8 {{ blocks }} ; DEC LR11 1 ;; SET LR13 CR0 ;;
 {% for _ in range(in0_d2 // 255) %}INC LR13 255 ;;{% endfor %}
 {% if in0_d2 % 255 %}INC LR13 {{ in0_d2 % 255 }} ;;{% endif %}
 BLT.S LR14 LR13 gather_next_{{ b }} ;;
 SET LR14 CR0 ; INC LR15 1 ;;
 SUB LR8 LR8 LR12 ;;
 SET LR13 CR0 ;; INC LR13 128 ;;
 BLT.S LR15 LR13 gather_next_{{ b }} ;;
 SET LR15 CR0 ; INC LR8 1 ;;
 gather_next_{{ b }}:
 BNE LR11 CR0 gather_row_{{ b }} ;;
 {% endfor %}
 {% endif %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 ADD LR6 LR2 {{ cr.K }} ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 DEC LR6 1 ;;
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 {% set mean_scale = cr.norm_scalar if channels == 384 else 'CR1' %}
 MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if channels == 384 %}
  MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR9 LR15 ;;
  {% elif channels == 768 %}
  {% for chunk in range(4) %}
   MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
  {% endfor %}
  {% else %}
  sum_loop:
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {% if channels == 384 %}
  {# Keep the reduced mean in R1 lane zero and broadcast in each subtract. #}
  ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.epsilon }} LR4 ; SET LR7 LR15 ;;
  LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR5 LR2 ;;
 {% else %}
 {{ average() }}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
 {% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
  {% if loop.first %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }} ; INC LR7 {{ 1 if loop.first else 2 }} ;;
  MULT.RC.VE LR4 LR3 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
  {% if channels == 768 %}{% for chunk in range(6) %}
    {% if loop.first %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
   {{ scalar(first=true,fmt=iq) }} ; INC LR7 2 ;;
  {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
  {% endfor %}
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
  {% endfor %}{% else %}
  center_loop:
  LD.MULT R0 LR5 {{ cr.in0 }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;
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
  {% endif %}
  {% endif %}
  variance_start:
  {% if channels == 768 %}
  SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
  {% elif channels != 384 %}SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;{% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
 {# The residual is retained for output; only the leading piece is squared. #}
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0 ; LD.MULT R0 LR0 {{ cr.epsilon }}{% endif %} ;;
 {% endfor %}{% else %}
  {% if channels == 768 %}{% for chunk in range(6) %}
   {# Retain the leading piece for both cross terms, and square the residual in place. #}
   MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
   MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
  {% endfor %}{% else %}
  variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
  {% endfor %}
  {% endif %}
  {% endif %}
 {% if channels == 384 %}
  {# Apply rsqrt directly to the reduced sum plus channel-scaled epsilon.
     Fold sqrt(channels) into gamma, then broadcast only the rsqrt result. #}
  MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE rsqrt {{ tail }} {{ q }} {{ cr.tmp }} LR0 ;;
  LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR5 LR2 ; SET LR9 LR15 ;;
  MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR14 ; LD.MULT R0 LR11 {{ cr.gamma }} ;;
  LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR4 ;;
 {% else %}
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
 {{ scalar(first=true,imm=cr.norm_scalar) }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
  {{ encode('LR1',2) }}
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;
   {{ load_parts(0,2) }}
   {% endif %}
 {% macro output_body(chunk=0) %}
  {% if channels != 384 %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% endif %}
  {% for i in range(2) %}
   {% if channels == 384 %}
   {{ mac('LR4',loop.first) }}
   {% if loop.first %} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR11 {{ cr.K }}
    {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% else %}
    {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% if channels == 768 and chunk %} ; INC LR5 1 ; SET LR10 LR11{% endif %}{% elif channels != 768 %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% if not loop.last %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR10 {{ cr.K }} ;;{% endif %}
   {% if loop.last %}{{ mac('LR3') }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;{% endif %}
   {% endif %}
 {% endfor %}
   LD.MULT R0 LR1 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {% for i in range(2) %}
    {% for reg in (['R1','R0'] if i == 0 or channels != 384 else ['R1']) %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
   {% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% elif loop.last and i == 1 %} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
  {% for i in range(2) %}
   {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% if channels == 384 and chunk %} ; INC LR5 1{% if chunk == 2 %} ; ADD LR2 LR6 CR1{% endif %}{% endif %}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5{% if channels == 384 %}{% if chunk < 2 %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.gamma }}{% else %} ; BLT.S LR2 LR12 row_loop{% endif %}{% elif channels == 768 and chunk < 5 %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% endif %} ;;
  {% endfor %}
  {% if channels == 768 %}
  LD.MULT R0 LR5 {{ cr.tmp }} ; ADD LR10 LR5 LR12 ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR10 ;;
  LD.MULT R0 LR10 {{ cr.tmp }} ;;
  ADD LR10 LR10 LR12 ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR10 ;;
  {% endif %}
  {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
  {% elif channels == 768 %}
   {# The next chunk advances the store pointer after this store. #}
  {% elif channels != 384 %}
 INC LR5 1 ; INC LR11 1{% if channels != 384 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
  ADD LR5 LR5 LR13 ;;
  {% if channels == 384 %}
 {% for chunk in range(3) %}{{ output_body(chunk) }}{% endfor %}
  {% elif channels == 768 %}
  {% for chunk in range(6) %}{{ output_body(chunk) }}{% endfor %}
   ADD LR2 LR6 CR1 ;;
   BLT.S LR2 LR12 row_loop ;;
  {% else %}
  output_loop:
 {{ output_body() }}
 row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 {% endif %}
  {# Gather each output channel into groups of 64 rows. #}
  SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
  SET LR14 CR0 ;;
  SET LR6 CR0 ;;
  {% for bit in range(31,-1,-1) %}ADD LR6 LR6 LR6 ;; {% if ((rows * ((channels + 127) // 128)) // (2 ** bit)) % 2 %}INC LR6 1 ;;{% endif %}{% endfor %}
 transpose_column:
  ADD LR15 LR12 LR13 ; SET LR7 CR0 ;;
 transpose_group:
  SET LR4 LR15 ;;
  {% for part in range(3) %}
  {% if part %}ADD LR15 LR4 LR6 ;;{% if part == 2 %}ADD LR15 LR15 LR6 ;;{% endif %}{% endif %}
  SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
  {% if out0_d1 % 64 %}
  SET LR6 CR0 ;; INC LR6 {{ out0_d1 % 64 }} ;;
  {% endif %}
  SET LR8 CR0 ;; INC LR8 64 ;;
  {% if out0_d1 % 64 %}
  SET LR9 CR0 ;; INC LR9 {{ out0_d1 // 64 }} ;;
  BLT.S LR7 LR9 transpose_full_count_{{ part }} ;;
  SET LR8 LR6 ;;
 transpose_full_count_{{ part }}:
  {% endif %}
 transpose_gather_{{ part }}:
  LD.MULT R0 LR15 {{ cr.tmp }} ;;
  MULT.EE LR10 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD0 LRD2 0 ; ADD LR15 LR15 {{ cr.K }} ; INC LR5 1 ;;
  ADDBI LRD2 1 ; BLT.S LR5 LR8 transpose_gather_{{ part }} ;;
  {% if part %}
  LD.MULT R0 LR0 {{ cr.tmp }} ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
  {% endif %}
  {% if not loop.last %}
  ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ;;
  LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR1 ;;
  {% endif %}
  {% endfor %}
  SUB LR15 LR15 LR6 ;; SUB LR15 LR15 LR6 ;;
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
  INC LR14 1 ; INC LR7 1 ;;
  SET LR9 CR0 ;; INC LR9 {{ (out0_d1 + 63) // 64 }} ;;
  BLT.S LR7 LR9 transpose_group ;;
  INC LR10 1 ; INC LR11 1 ;;
  SET LR8 CR0 ;; INC LR8 128 ;;
  BLT.S LR10 LR8 transpose_next ;;
  SET LR10 CR0 ; INC LR12 1 ;;
 transpose_next:
  SET LR8 CR0 ;;
  {% for bit in range(31,-1,-1) %}ADD LR8 LR8 LR8 ;; {% if (out0_d2 // (2 ** bit)) % 2 %}INC LR8 1 ;;{% endif %}{% endfor %}
  BLT.S LR11 LR8 transpose_column ;;
  HALT ;;
