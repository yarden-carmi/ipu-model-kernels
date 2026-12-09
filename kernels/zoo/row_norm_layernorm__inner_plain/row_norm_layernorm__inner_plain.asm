{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set pipelined = channels == 384 or channels == 768 %}
 {% set chunks = (channels + 127) // 128 %}
{% set blocked = out0_d0 == 1 and out0_d1 == rows and rows % 16 == 0 and (rows <= 128 or rows == 256) and channels % 128 == 0 %}
{% macro gather_chunk(chunk) %}
 {% set count = [128, channels - 128 * chunk] | min %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR10 CR0 ;;
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 {% if count > 1 %}
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR4 LR4 LR14 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 {% if count > 2 %}
 INC LR10 {{ count - 2 }} ;;
 gather_channel_{{ chunk }}:
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR4 LR4 LR14 ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADDBI LRD2 1 ; DEC LR10 1 ; BLT.S CR1 LR10 gather_channel_{{ chunk }} ;;
 {% endif %}
 ADDBI LRD2 1 ;;
 {% endif %}
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ;;
 ADD LR4 LR4 LR14 ; ACTIVATE.QUANTIZE identity {{ full if count == 128 else tail }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 1 ;;
{% endmacro %}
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
{% macro average(save_mean=false) %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 {{ cr.K }} ;;
 ADD LR10 LR10 {{ cr.K }} ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if save_mean %} ; SET LR1 LR13 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
 {% macro store(ds) %}
 ADD LR1 LR5 LR5 ;;
 ADD LR1 LR1 {{ cr.affine_base }} ;;
  {{ encode('LR1',2,ds) }}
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
   {% if pipelined %}INC LR13 27 ; DEC LR12 1 ;;{% endif %}
row_loop:
 ADD LR6 LR2 {{ cr.K }} ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% if channels % 128 %}DEC LR6 1 ;;{% endif %}
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 {% set mean_scale = 'CR1' %}
 MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels % 128 == 0 %} ; DEC LR6 1{% endif %}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
  {# Reserve the last chunk for the final reduction, even when it is full. #}
  {% if channels > 256 %}
  {% if channels == 384 %}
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
 MULT.VE LR0 {{ mean_scale }} 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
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
  {% if pipelined %}
  {{ average(true) }}
  {% for i in range(1) %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {% endfor %}
 SET LR1 LR13 ; SET LR5 LR2 ; SET LR9 LR15 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
   {% for slot in slots[1:2] %}
  INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }} ;;
 {% endfor %}
 {% else %}
 {{ average() }}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% endif %}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1{% if channels == 768 or channels == 512 or channels == 384 %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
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
   {% if channels == 768 or channels == 512 or channels == 384 %}{% for chunk in range((channels + 127) // 128) %}
   {{ scalar(first=true,fmt=iq) }} ; INC LR7 2 ;;
   {% for slot in (slots[:2] if pipelined else slots) %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
  {% endfor %}
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
     {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; {% if loop.last %}SET LR9 LR15{% else %}INC LR9 2{% endif %} ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% elif pipelined %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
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
  {% if false %}
  SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    {% else %}{% if not pipelined %}SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;{% endif %}{% endif %}
  {% if false %}{% for chunk in range(3) %}
   MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
   MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
   MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0 ; LD.MULT R0 LR0 {{ cr.epsilon }}{% endif %} ;;
 {% endfor %}{% else %}
   {% if pipelined %}
  {% for chunk in range(chunks) %}
    {# Keep both cross terms; omit the second-order residual square. #}
   MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
     MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0{% endif %} ;;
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
 {% if false %}
  {# Apply rsqrt directly to the reduced sum plus channel-scaled epsilon.
     Fold sqrt(channels) into gamma, then broadcast only the rsqrt result. #}
  MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE rsqrt {{ tail }} {{ q }} {{ cr.tmp }} LR0 ;;
  LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR5 LR2 ; SET LR9 LR15 ;;
  MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR14 ; LD.MULT R0 LR11 {{ cr.gamma }} ;;
  LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR4 ;;
 {% else %}
  {% if not pipelined %}
  {{ average() }}
  LD.MULT R0 LR0 {{ cr.epsilon }} ;;
  {% endif %}
    {# On the sum-of-squares path only lane zero contains the reduction. #}
    {% set stat_ds = tail if pipelined else full %}
    {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ stat_ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 {# Store variance and its residual while keeping the rsqrt seed resident. #}
  ACTIVATE.QUANTIZE identity {{ stat_ds }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ stat_ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR1 CR1 ;;
 LD.MULT R0 LR1 {{ cr.epsilon }} ;;
 {{ scalar(first=true) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ;;
 {{ mac('LR4') | replace('ACC.ADD','ACC.SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ; ACTIVATE.QUANTIZE identity {{ stat_ds }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0',true) }} ;;
 {# Halve the relative correction, then add the seed. #}
  {{ encode('LR1',1,stat_ds) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {% if pipelined %}
  MULT.EE LR0 {{ cr.norm_scalar }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
  MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
  {% else %}
  {{ scalar(first=true,imm=cr.norm_scalar) }} ;;
  MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
  {% endif %}
  {{ encode('LR1',2) }}
    {% if not pipelined %}SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;{% endif %}
   {{ load_parts(0,2) }}
   {% endif %}
 {% macro output_body(chunk=0) %}
 {% if pipelined %}
   {# R0 enters with gamma's leading piece. Load each next operand after
       its predecessor's final use, and retire the output with the last bias.
       Retain first-order residual products in both affine multiplies. #}
   {{ mac('LR0',true) }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR10 LR11 ;{% if chunk %} INC LR5 1 ;{% endif %} ;;
   {{ mac('LR3') }} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
    {{ mac('LR0') }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
   LD.MULT R0 LR1 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
   {% for i in range(2) %}
    MULT.RC.VV LR8 R1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
    {% if loop.first %}MULT.RC.VV LR8 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;{% endif %}
   {% endfor %}
   {{ scalar() }} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }} ; INC LR11 1 ;;
        {{ scalar() }} ;;
        {{ store(full) }}
        {% if chunk + 1 < chunks %}LD.MULT R0 LR11 {{ cr.gamma }}{% else %}ADD LR2 LR6 CR1 ; BLT.S LR6 LR12 row_loop{% endif %} ;;
 {% else %}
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
     {{ store(tail if channels % 128 and chunk == (channels + 127) // 128 - 1 else full) }}
   {% endif %}
 {% endfor %}
   INC LR5 1 ; INC LR11 1{% if (channels + 127) // 128 > 6 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
   output_loop:
   {% if pipelined %}LD.MULT R0 LR11 {{ cr.gamma }} ;;{% endif %}
  {% if (channels + 127) // 128 <= 6 %}{% for chunk in range((channels + 127) // 128) %}{{ output_body(chunk) }}{% endfor %}{% else %}{{ output_body() }}{% endif %}
 row_next:
  {% if not pipelined %}ADD LR2 LR6 CR1 ;;
   BLT.S LR2 LR12 row_loop ;;
  {% endif %}
   B transpose_output ;;
 transpose_output:
 {% if blocked %}
 {% macro constant(reg, value) %}
 SET {{ reg }} CR0 ;;
 {% for n in range(0, value, 255) %}INC {{ reg }} {{ [255, value - n] | min }} ;;{% endfor %}
 {% endmacro %}
 {% macro bytes(reg, first, stride) %}
 SET {{ reg }} CR0 ;;
 {% for i in range(4) %}
 {% if not loop.first %}{% for b in range(8) %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}{% endif %}
 {% if first + (3-i)*stride %}INC {{ reg }} {{ first + (3-i)*stride }} ;;{% endif %}
 {% endfor %}
 {% endmacro %}
 {% set height = [128, rows] | min %}
 {{ constant('LR0', 0) }}
 {{ constant('LR6', 65 + 7 * chunks) }}
 {{ constant('LR13', 0) }}
  {{ constant('LR7', 3 * (height // 16 - 1)) }}
 {{ bytes('LR8', 0, 16) }}
 {{ bytes('LR9', 64, 16) }}
 SET LR12 {{ cr.K }} ;;
 ADD LR12 LR12 LR12 ;;
 tiled_tile:
 SET LR5 LR6 ;;
 tiled_chunk:
 {{ bytes('LR2', 0, 1) }}
 {{ bytes('LR3', 4, 1) }}
 {{ constant('LR15', 16) }}
 tiled_group:
 SET LR1 LR5 ; SET LR4 CR0 ;;
 tiled_pack:
 SET LR10 LR1 ;;
 {% for piece in range(2) %}
 {% if piece %}INC LR1 1 ;{% endif %} LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for lane in range(16) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD8 0{% if lane < 15 or piece %} ; ADD LR1 LR1 LR12{% endif %}{% if lane %} ; ADDBI LRD8 1{% endif %}{% if lane < 15 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ; ADDBI LRD8 -15 {% if not piece %}; SET LR1 LR10{% endif %} ;;
  {% if not piece %}
  LD.MULT R0 LR4 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
  INC LR4 1 ;;
  {% endif %}
 {% endfor %}
  DEC LR1 1 ; INC LR4 1 ; SET LR14 CR0 ; BLT.S LR4 LR7 tiled_pack ;;
  {{ constant('LR1', 112) }}
 tiled_channel:
 SET LR4 CR0 ; SET LR10 LR14 ; SET LR11 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ;;
  INC LR11 1 ; LD.MULT R0 LR11 {{ cr.epsilon }} ;;
 {% for block in range(height // 16) %}
  {% for piece in range(3) %}
   MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first and block == 0 %}.FIRST{% endif %}{% if loop.last and block == height // 16 - 1 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13{% else %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}
 {% if not loop.last %}INC LR11 1 ; LD.MULT R0 LR11 {{ cr.epsilon }} ; DEC LR10 16 ;;{% endif %}
  {% endfor %}
   INC LR13 {{ (rows+127)//128 }} ; INC LR14 16 ; BLT.S LR14 LR1 tiled_channel ;;
  ADDBI LRD2 8 ; DEC LR15 1 ;;
 BLT.S CR0 LR15 tiled_group ;;
 INC LR5 2 ;;
 {% if rows > 128 %}
 {{ constant('LR11', 2 * channels) }}
 BLT.S LR13 LR11 tiled_chunk ;;
 BEQ LR13 LR11 tiled_second_tile ;;
 HALT ;;
 tiled_second_tile:
 {{ constant('LR13', 1) }}
 {{ constant('LR6', 65 + 7 * chunks + 256 * chunks) }}
 B tiled_tile ;;
 {% else %}
 {{ constant('LR11', channels) }}
 BLT.S LR13 LR11 tiled_chunk ;;
 HALT ;;
 {% endif %}
 {% else %}
 {# Transpose the completed inner-lane rows into the requested outer layout. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR13 CR0 ;;
transpose_batch:
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 SET LR12 CR0 ;;
transpose_out_channel:
 SET LR7 CR0 ;;
transpose_block:
 SET LR8 CR0 ; ADD LR9 LR2 LR4 ;;
 ADD LR9 LR9 LR7 ;; ADD LR9 LR9 LR9 ;;
  ADD LR9 LR9 {{ cr.affine_base }} ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 SET LR10 LR6 ; SET LR14 CR0 ;;
 INC LR14 128 ;;
 {% for i in range(0, out0_d1, 255) %}{% if loop.first %}SET LR11 CR0 ;;{% endif %}INC LR11 {{ [255, out0_d1-i] | min }} ;;{% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
transpose_out_row:
 MULT.EE LR5 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.SUM LR8 {{ tail }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.EE LR5 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.SUM LR8 {{ tail }} ; ADD LR9 LR9 {{ cr.K }} ; INC LR10 1 ;;
 ADD LR9 LR9 {{ cr.K }} ; INC LR8 1 ;;
 DEC LR9 1 ;;
 BGE.S LR10 LR11 transpose_block_done ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ; BLT.S LR8 LR14 transpose_out_row ;;
transpose_block_done:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 INC LR3 1 ;;
 SET LR10 {{ cr.K }} ;;
 {% for i in range(7) %}ADD LR10 LR10 LR10 ;;{% endfor %}
 ADD LR7 LR7 LR10 ;;
 INC LR6 128 ;;
 {% for i in range(0, out0_d1, 255) %}{% if loop.first %}SET LR11 CR0 ;;{% endif %}INC LR11 {{ [255, out0_d1-i] | min }} ;;{% endfor %}
 BLT.S LR6 LR11 transpose_block ;;
 SET LR6 CR0 ; INC LR5 1 ; INC LR12 1 ;;
 SET LR11 CR0 ;; INC LR11 128 ;;
 BNE LR5 LR11 transpose_channel_next ;;
 SET LR5 CR0 ; INC LR4 1 ;;
transpose_channel_next:
 {% for i in range(0, channels, 255) %}{% if loop.first %}SET LR11 CR0 ;;{% endif %}INC LR11 {{ [255, channels-i] | min }} ;;{% endfor %}
 BLT.S LR12 LR11 transpose_out_channel ;;
 {% for i in range(0, out0_d1, 255) %}{% if loop.first %}SET LR11 CR0 ;;{% endif %}INC LR11 {{ [255, out0_d1-i] | min }} ;;{% endfor %}
 SET LR10 CR0 ;;
transpose_batch_advance:
 ADD LR2 LR2 {{ cr.K }} ; INC LR10 1 ; BLT.S LR10 LR11 transpose_batch_advance ;;
 INC LR13 1 ;;
 {% for i in range(0, out0_d0, 255) %}{% if loop.first %}SET LR11 CR0 ;;{% endif %}INC LR11 {{ [255, out0_d0-i] | min }} ;;{% endfor %}
 BLT.S LR13 LR11 transpose_batch ;;
  HALT ;;
 {% endif %}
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
  {% if rows > 128 %}SET LR14 CR7 ;; ADD LR14 LR14 LR14 ;;{% endif %}
  INC LR5 2 ; {% if rows > 128 %}BLT.S LR13 LR14 blocked_chunk{% else %}BLT.S LR13 CR7 blocked_chunk{% endif %} ;;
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
  BLT.S LR3 CR7 transpose_channel ;;
 ADD LR13 LR13 LR9 ;;
  {{ next_tile() }}
   HALT ;;
 {% endif %}
 {% if false %}
 transpose_packed:
  SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
  SET LR8 CR0 ;;
  SET LR5 CR0 ; SET LR10 {{ cr.K }} ; SET LR11 CR0 ;;
  ADD LR10 LR10 LR10 ;; ADD LR10 LR10 {{ cr.K }} ;;
  INC LR11 {{ out0_d1 if out0_d1 <= 128 else 128 }} ;;
  {% if out0_d1 > 128 %}{% for i in range(out0_d1 // 128 - 1) %}INC LR11 128 ;;{% endfor %}{% if out0_d1 % 128 %}INC LR11 {{ out0_d1 % 128 }} ;;{% endif %}{% endif %}
   SET LR12 CR7 ;;
  SET LR13 CR0 ;; INC LR13 128 ;;
 packed_group:
  SET LR9 LR3 ;; INC LR9 1 ;;
  SET LR2 CR0 ; SET LR6 CR0 ;;
  ADD LR1 LR4 LR4 ;; ADD LR1 LR1 LR4 ;; ADD LR1 LR1 {{ cr.K }} ;;
  ADD LR1 LR1 {{ cr.K }} ;; ADD LR1 LR1 {{ cr.K }} ;; ADD LR1 LR1 {{ cr.K }} ;; INC LR1 65 ;;
 packed_block:
  MULT.VE LR8 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 packed_lane:
  MULT.EE LR5 CR1 0 LR8 {{ full }} {{ q }} ; AGG.SUM LR6 {{ tail }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  MULT.EE LR5 CR1 0 LR8 {{ full }} {{ q }} ; AGG.SUM LR6 {{ tail }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  MULT.EE LR5 CR1 0 LR8 {{ full }} {{ q }} ; AGG.SUM LR6 {{ tail }} ; ADD LR1 LR1 LR10 ; INC LR2 1 ;;
  DEC LR1 2 ; INC LR6 1 ; BNE LR2 LR11 packed_check_block ;;
  INC LR3 1 ; INC LR5 1 ; SET LR2 CR0 ;;
  {% if channels > 128 %}
  BNE LR5 LR13 packed_no_chunk ;;
  SET LR5 CR0 ; INC LR4 1 ;;
 packed_no_chunk:
  {% endif %}
  ADD LR1 LR4 LR4 ;; ADD LR1 LR1 LR4 ;; ADD LR1 LR1 {{ cr.K }} ;;
  ADD LR1 LR1 {{ cr.K }} ;; ADD LR1 LR1 {{ cr.K }} ;; ADD LR1 LR1 {{ cr.K }} ;; INC LR1 65 ;;
  BEQ LR3 LR9 packed_finish_group ;;
  BEQ LR3 LR12 packed_finish_group ;;
 packed_check_block:
  LD.MULT R0 LR1 {{ cr.tmp }} ; BLT.S LR6 LR13 packed_lane ;;
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; SET LR6 CR0 ;;
  INC LR0 1 ; B packed_block ;;
 packed_finish_group:
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
  INC LR0 1 ;;
   BLT.S LR3 LR12 packed_group ;;
   HALT ;;
 {% endif %}
