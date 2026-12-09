{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set direct = false %}
{% set blocked = out0_d0 == 1 and out0_d1 == rows and rows % 16 == 0 and (rows <= 128 or rows == 256) and channels % 128 == 0 %}
{% macro at(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% for i in range(n // 128) %}INC {{ reg }} 128 ;;{% endfor %}
 {% if n % 128 %}INC {{ reg }} {{ n % 128 }} ;;{% endif %}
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
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 {{ cr.K }} ;;
 ADD LR10 LR10 {{ cr.K }} ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% macro next_tile() %}
  SET LR2 LR13 ; SET LR15 CR0 ; SET LR14 CR0 ;;
  INC LR15 32 ; INC LR14 9 ;;
  SET LR0 CR0 ; SET LR3 CR0 ;;
  INC LR3 128 ; SET LR4 CR0 ;;
  INC LR4 128 ; SET LR8 CR0 ;;
  INC LR4 128 ; INC LR8 128 ;;
  INC LR8 128 ;;
  INC LR8 128 ;;
  BLT.S LR2 LR12 row_loop ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 ADD LR6 LR2 {{ cr.K }} ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% if channels <= 128 %}DEC LR6 1 ;;{% endif %}
 {% if channels % 128 and channels <= 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 {% set mean_scale = 'CR1' %}
 MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; DEC LR6 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if false %}
  MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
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
 MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }} ;;
 {% endif %}
 {% if channels % 128 and channels <= 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
  {% if false %}
   {{ average() }}
   SET LR9 LR15 ;;
   {# Keep the reduced mean in R1 lane zero and broadcast in each subtract. #}
   ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
   LD.MULT R0 LR0 {{ cr.tmp }} ;;
   MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; SET LR1 CR0 ;;
   INC LR1 8 ;;
   ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
   LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR8 ;;
   SET LR1 CR1 ;;
   LD.MULT.CYCLIC LR1 {{ cr.epsilon }} LR4 ; SET LR7 LR15 ;;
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
  {% if false %}{% for chunk in range(3) %}
 {% if loop.first %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }} ; INC LR7 {{ 1 if loop.first else 2 }} ;;
   MULT.RC.VE LR4 LR3 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
   MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
   {% if channels == 768 or channels == 512 %}{% for chunk in range((channels + 127) // 128) %}
   {% if loop.first %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
   {{ scalar(first=true,fmt=iq) }} ; INC LR7 2 ;;
  {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
  {% endfor %}
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; {% if loop.last %}SET LR9 LR15{% else %}INC LR9 2{% endif %} ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
  {% endfor %}{% else %}
  {% if channels % 128 and (channels + 127) // 128 <= 32 %}{% for chunk in range((channels + 127) // 128) %}
  LD.MULT R0 LR5 {{ cr.in0 }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;
 {{ scalar(first=true,fmt=iq) }} ;;
 {% for slot in slots %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last and channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
  {% if loop.last %}{{ encode('LR9',2,tail) }}{% else %}
  {{ encode('LR9',2) }}
  INC LR9 1 ; INC LR5 1 ;;
  {% endif %}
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
  {% endif %}
  variance_start:
  {% if false %}
  SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    {% else %}{% if channels != 768 %}SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;{% endif %}{% endif %}
  {% if false %}{% for chunk in range(3) %}
   MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
   MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0 ; LD.MULT R0 LR0 {{ cr.epsilon }}{% endif %} ;;
 {% endfor %}{% else %}
  {% if channels == 768 %}LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
  {% for chunk in range(6) %}
   {# Retain the leading piece for both cross terms, and square the residual in place. #}
   MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
   MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
  {% endfor %}{% else %}
  {% if (channels + 127) // 128 <= 32 %}{% for chunk in range((channels + 127) // 128) %}
  LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
  MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
  {% for slot in ['LR3','LR0','LR3'] %}
  MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1{% endif %} ;;
  {% endfor %}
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
  {% endif %}
 {% if false %}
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
  SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
  {% for i in range(2) %}
   {% if false %}
   {{ mac('LR4',loop.first) }}
   {% if loop.first %} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR11 {{ cr.K }}
    {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% else %}
    {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% else %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% if not loop.last %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR10 {{ cr.K }} ;;{% endif %}
   {% if loop.last %}{{ mac('LR3') }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;{% endif %}
   {% endif %}
 {% endfor %}
   LD.MULT R0 LR1 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {% for i in range(2) %}
    {% for reg in ['R1','R0'] %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
   {% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% elif loop.last and i == 1 %} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
  {% for i in range(2) %}
   {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
   {% if loop.last %}
    {% if direct %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if channels % 128 and chunk == (channels + 127) // 128 - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ;;
    {% else %}
    ADD LR1 LR5 LR5 ;; INC LR1 {{ 65 + 4 * ((channels + 127) // 128) }} ;;
    {{ encode('LR1',2,tail if channels % 128 and chunk == (channels + 127) // 128 - 1 else full) }}
    {% endif %}
   {% endif %}
 {% endfor %}
  INC LR5 1 ; INC LR11 1{% if (channels + 127) // 128 > 6 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endmacro %}
  output_loop:
  {% if (channels + 127) // 128 <= 6 %}{% for chunk in range((channels + 127) // 128) %}{{ output_body(chunk) }}{% endfor %}{% else %}{{ output_body() }}{% endif %}
 row_next:
 {% if direct %}
 {% for i in range(out0_d0) %}ADD LR2 LR2 {{ cr.K }} ;;{% endfor %}
 BLT.S LR2 LR12 row_loop ;;
 SUB LR2 LR2 LR12 ;;
 ADD LR2 LR2 {{ cr.K }} ;;
 BLT.S LR13 LR12 row_loop ;;
 HALT ;;
 {% else %}
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
  SET LR5 CR0 ; SET LR11 CR0 ; SET LR3 CR0 ;;
  SET LR4 CR0 ;;
pair:
{% for group in range((out0_d1 + 63) // 64) %}
  {% for segment in range((out0_d0 * 64 + 127) // 128) %}
  MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
  {% set start = segment * 128 %}
  {% set end = [(segment + 1) * 128, ([64, out0_d1 - group * 64] | min) * out0_d0] | min %}
  {% if end > start %}
  SET LR8 CR0 ; SET LR9 LR4 ;;
  {% set srcbase = 65 + 4 * ((channels + 127) // 128) + (group * 64 * out0_d0 + start) * 2 * ((channels + 127) // 128) %}
  {% if srcbase > 1024 %}
  SET LR10 CR0 ;;
  {% for bit in range(srcbase.bit_length()-1, -1, -1) %}
  {% if not loop.first %}ADD LR10 LR10 LR10 ;;{% endif %}
  {% if (srcbase // (2 ** bit)) % 2 %}INC LR10 1 ;;{% endif %}
  {% endfor %}
  ADD LR9 LR9 LR10 ;;
  {% else %}
  {% for i in range(srcbase // 128) %}INC LR9 128 ;;{% endfor %}
  {% if srcbase % 128 %}INC LR9 {{ srcbase % 128 }} ;;{% endif %}
  {% endif %}
  DEC LR8 1 ; SET LR10 CR0 ;;
  {% set lastlane = end - start - 1 %}
  {% for i in range(lastlane // 128) %}INC LR10 128 ;;{% endfor %}
  {% if lastlane % 128 %}INC LR10 {{ lastlane % 128 }} ;;{% endif %}
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
trans_{{ group }}_{{ segment }}:
  MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ cr.transpose_ds }}.L ; INC LR8 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
  MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ cr.transpose_ds }}.L ; INC LR9 {{ 2 * ((channels + 127) // 128) - 1 }} ; LD.MULT R0 LR9 {{ cr.tmp }} ; BLT.S LR8 LR10 trans_{{ group }}_{{ segment }} ;;
  {% endif %}
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds ~ '.H' if end > start and end - start < 128 else (full if end > start else 'CR0.L') }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
  INC LR5 1 ;;
  {% endfor %}
{% endfor %}
  INC LR3 1 ;;
  SET LR10 CR0 ;; INC LR10 128 ;;
  BNE LR3 LR10 pair_next ;;
  SET LR3 CR0 ; INC LR4 2 ;;
pair_next:
  {{ at('LR10',channels) }}
  INC LR11 1 ;;
  BLT.S LR11 LR10 pair ;;
  HALT ;;
 {% endif %}
{% if false %}
out_channel:
  SET LR6 CR0 ; SET LR7 CR0 ;;
out_block:
  SET LR8 CR0 ; SET LR9 LR4 ;; DEC LR8 1 ;;
  INC LR9 {{ 65 + 4 * ((channels + 127) // 128) }} ;; ADD LR9 LR9 LR7 ;;
  MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
  {% if rows <= 128 %}{{ at('LR10',rows) }}{% else %}{{ at('LR10',127) }}{% endif %}
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
out_row:
  MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ cr.transpose_ds }}.L ; INC LR8 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
  MULT.EE LR3 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ cr.transpose_ds }}.L ; INC LR6 1 ; INC LR9 {{ 2 * ((channels + 127) // 128) - 1 }} ; LD.MULT R0 LR9 {{ cr.tmp }} ; {% if rows <= 128 %}BLT.S LR6 LR10 out_row{% else %}BLT.S LR8 LR10 out_row{% endif %} ;;
out_store:
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_ds ~ '.H' if rows == 64 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;; INC LR2 1 ;;
  {% if rows < 128 %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;; INC LR2 1 ;;{% endif %}
  {% if rows > 128 %}{% for i in range(2 * ((channels + 127) // 128)) %}INC LR7 128 ;;{% endfor %} {{ at('LR10',rows) }} BLT.S LR6 LR10 out_block ;;{% endif %}
  INC LR3 1 ; SET LR10 CR0 ;; INC LR10 128 ;; BNE LR3 LR10 out_next ;;
  SET LR3 CR0 ; INC LR4 2 ;;
out_next:
  {{ at('LR10',channels * ((out0_d1 + 63) // 64) * ((out0_d0 * 64 + 127) // 128)) }} BLT.S LR2 LR10 out_channel ;;
 HALT ;;
{% if false %}
 tile_check:
 {# LR13 is the first input row in this tile. #}
 SET LR9 {{ cr.K }} ;;
 {% for i in range(7) %}ADD LR9 LR9 LR9 ;;{% endfor %}
 SUB LR7 LR2 LR13 ;;
 BEQ LR7 LR9 transpose_setup ;;
 BLT.S LR2 LR12 row_loop ;;
transpose_setup:
{% if blocked %}
  {# Pack eight channels from sixteen rows into a vector. Keep the two
     affine pieces separate and retain a residual for each packed vector. #}
  {% macro pattern(reg, bytes) %}
  SET {{ reg }} CR0 ;;
  {% for byte in bytes %}
    {% if not loop.first %}
      {% for i in range(8) %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}
    {% endif %}
    {% if byte %}INC {{ reg }} {{ byte }} ;;{% endif %}
  {% endfor %}
  {% endmacro %}
  SET LR0 CR0 ; SET LR7 {{ cr.K }} ;;
  {% if rows > 128 %}
  SET LR13 CR0 ; BEQ LR2 LR12 blocked_second_tile ;;
  B blocked_tile_selected ;;
blocked_second_tile:
  INC LR13 1 ;;
blocked_tile_selected:
  SET LR12 {{ cr.K }} ;;
  {% for i in range(7) %}ADD LR12 LR12 LR12 ;;{% endfor %}
  {% else %}SET LR13 CR0 ;;{% endif %}
  ADD LR7 LR7 LR7 ;;
  SET LR5 LR7 ;;
  INC LR5 32 ; ADD LR6 LR12 LR12 ;;
  ADD LR6 LR6 LR5 ;;
  ADD LR12 LR6 CR0 ;;
  INC LR12 {{ [rows,128] | min // 4 - 1 }} ;;
  {{ pattern('LR10', [3,2,1,0]) }}
  {{ pattern('LR11', [7,6,5,4]) }}
  {% for i in range(4) %}ADD LR10 LR10 LR10 ; ADD LR11 LR11 LR11 ;;{% endfor %}
blocked_chunk:
  {{ pattern('LR2', [3,2,1,0]) }}
  {{ pattern('LR3', [7,6,5,4]) }}
blocked_group:
  SET LR14 LR5 ; SET LR4 LR6 ;;
  DEC LR4 1 ;;
blocked_pack:
  {% for piece in range(2) %}
  SET LR1 LR14 ; SET LR8 LR10 ; SET LR9 LR11 ;;
  {% if piece %}INC LR1 1 ;{% endif %} LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {% for lane in range(16) %}
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD8 0 ; ADD LR1 LR1 LR7{% if not loop.first %} ; ADDBI LRD8 1{% endif %} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {% endfor %}
  INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
  LD.MULT R0 LR4 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
  {% endfor %}
  ADD LR14 LR1 CR0 ;;
  DEC LR14 1 ; BLT.S LR4 LR12 blocked_pack ;;

  SET LR8 CR0 ; SET LR15 LR13 ;;
  INC LR15 {{ 14 if rows > 128 else 7 }} ;;
blocked_channel:
  SET LR1 LR6 ; SET LR14 LR8 ; SET LR9 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.epsilon }} ;;
blocked_unpack:
  {# Align this channel's 16 values with the destination row block. The
     mask discards other lanes and restores the affine scale (x128). #}
  {% for piece in range(4) %}
  MULT.RC.VV LR14 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR1 1{% if not loop.last %} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% else %} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.epsilon }} ; BLT.S LR1 LR12 blocked_next_rows{% endif %} ;;
  {% endfor %}
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
  INC LR13 {{ 2 if rows > 128 else 1 }} ; INC LR8 16 ; BLT.S LR13 LR15 blocked_channel ;;
  ADDBI LRD2 8 ;;
  BGE.S LR3 CR0 blocked_group ;;
  {% if rows > 128 %}SET LR14 {{ cr.channels }} ;; ADD LR14 LR14 LR14 ;;{% endif %}
  INC LR5 2 ; {% if rows > 128 %}BLT.S LR13 LR14 blocked_chunk{% else %}BLT.S LR13 {{ cr.channels }} blocked_chunk{% endif %} ;;
  {% if rows > 128 %}
  BNE LR13 LR14 blocked_done ;;
  SET LR12 {{ cr.K }} ; SET LR13 CR0 ; SET LR2 CR0 ;;
  {% for i in range(8) %}ADD LR12 LR12 LR12 ;;{% endfor %}
  {% for i in range(7) %}{% if loop.first %}SET LR13 {{ cr.K }} ;;{% endif %}ADD LR13 LR13 LR13 ;;{% endfor %}
  {{ next_tile() }}
blocked_done:
  {% endif %}
  HALT ;;
{% endif %}
blocked_next_rows:
  DEC LR14 16 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; B blocked_unpack ;;
{% else %}
 {# Count output row blocks and the current block index. #}
 SET LR14 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
tile_count:
 INC LR14 1 ; ADD LR7 LR7 LR9 ;;
 BLT.S LR7 LR12 tile_count ;;
 SET LR7 CR0 ;;
tile_index:
 BEQ LR7 LR13 tile_ready ;;
 ADD LR7 LR7 LR9 ; INC LR15 1 ; B tile_index ;;
tile_ready:
 SET LR0 CR0 ; SET LR3 CR0 ;;
  SET LR7 LR15 ; SUB LR15 LR2 {{ cr.K }} ;;
  SET LR2 LR7 ;;
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 INC LR10 128 ; SET LR11 {{ cr.K }} ;;
 ADD LR11 LR11 {{ cr.K }} ;;
 INC LR11 32 ;;
 SET LR6 {{ cr.K }} ;;
  ADD LR6 LR6 {{ cr.K }} ;;
  DEC LR6 1 ;;
transpose_channel:
 SET LR7 LR13 ; SET LR8 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; DEC LR8 1 ; ADD LR1 LR11 LR4 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
transpose_row:
 {# Both pieces accumulate into the same lane. Advance it on the leading piece,
    and compare the cycle-start input pointer against the tile's last row. #}
  MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ full }} ; INC LR8 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ full }} ; ADD LR7 LR7 {{ cr.K }} ; ADD LR1 LR1 LR6 ; LD.MULT R0 LR1 {{ cr.tmp }} ; BLT.S LR7 LR15 transpose_row ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 ADD LR2 LR2 LR14 ;;
 INC LR3 1 ; INC LR5 1 ;;
 BNE LR5 LR10 transpose_next ;;
 SET LR5 CR0 ; INC LR4 2 ;;
transpose_next:
 BLT.S LR3 {{ cr.channels }} transpose_channel ;;
 ADD LR13 LR13 LR9 ;;
  {{ next_tile() }}
  HALT ;;
{% endif %}
{% endif %}
