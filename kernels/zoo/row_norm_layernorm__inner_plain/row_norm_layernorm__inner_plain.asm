{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set pipelined = channels == 384 or channels == 768 %}
{% set vector_stats = false %}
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
{% macro byte_pattern(reg, start, step) %}
 SET {{ reg }} CR0 ;;
 INC {{ reg }} {{ start + 3 * step }} ;;
 {% for i in range(2, -1, -1) %}
  {% for bit in range(8) %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}
  {% if start + i * step %}INC {{ reg }} {{ start + i * step }} ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro tiled_gather() %}
 {# Pack 8 tokens x 8 channels per scratch row. In the second pass,
    scatter eight adjacent channels at once into each output-layout row. #}
 SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 SET LR13 CR0 ;;
gather_tile_batch:
 SET LR14 {{ cr.geometry }}.L ;;
 {{ byte_pattern('LR6', 0, 1) }}
 {{ byte_pattern('LR7', 4, 1) }}
gather_tile:
 SET LR1 LR8 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR11 {{ chunks * 16 - 1 }} ;;
 {{ byte_pattern('LR4', 0, 8) }}
 {{ byte_pattern('LR5', 32, 8) }}
gather_pack:
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 {% for c in range(8) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD6 LRD4 0 ; INC LR1 1{% if not loop.first %} ; ADDBI LRD4 1{% endif %}{% if not loop.last %} ; LD.MULT R0 LR1 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ tail }} {{ iq }} {{ cr.tmp }} LR10{% endif %} ;;
 {% endfor %}
 INC LR10 1 ; ADDBI LRD4 -7 ; BLT.S LR10 LR11 gather_pack ;;
 {{ byte_pattern('LR2', 0, 1) }}
 {{ byte_pattern('LR3', 4, 1) }}
 SET LR4 LR2 ; SET LR5 LR3 ; SET LR1 CR0 ;;
 INC LR1 7 ;;
gather_unpack_token:
 SET LR10 CR0 ;;
gather_unpack_chunk:
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% for c in range(16) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD2 LRD4 0{% if not loop.first %} ; ADDBI LRD4 8{% endif %}{% if not loop.last %} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR9{% endif %} ;;
 {% endfor %}
 INC LR9 1 ; INC LR10 1 ; ADDBI LRD4 -120 ; BLT.S LR10 LR11 gather_unpack_chunk ;;
 DEC LR14 1 ;;
 BEQ LR14 CR0 gather_tile_next_batch ;;
 ADDBI LRD2 8 ; DEC LR1 1 ; BLT.S CR0 LR1 gather_unpack_token ;;
 ADDBI LRD6 8 ; B gather_tile ;;
gather_tile_next_batch:
 ADD LR8 LR8 LR15 ; INC LR13 1 ;;
 BLT.S LR13 {{ cr.geometry }}.H gather_tile_batch ;;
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
{% macro average(save_mean=false, vector=false) %}
 {% macro mul(slot) %}{% if vector %}MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }}{% else %}MULT.RC.VE {{ slot }} LR0 0 LR0 {{ full }} {{ q }}{% endif %}{% endmacro %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 {{ cr.K }} ;;
 ADD LR10 LR10 {{ cr.K }} ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR3 ;;
 {{ mul('LR0') }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.gamma }} LR4 ;;
 {{ mul('LR3') }} ; ACC.ADD ;;
 {{ mul('LR4') }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mul('LR0') }} ; ACC.ADD ;;
 {{ mul('LR3') }} ; ACC.ADD{% if save_mean %} ; SET LR1 LR13 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.out0 }} LR5 ;;
 SET LR10 LR5 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 INC LR10 {{ 65 + 4 * chunks }} ;;
 ADD LR10 LR10 LR12 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR10 ;;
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
{% macro inverse_std() %}
  LD.MULT R0 LR0 {{ cr.epsilon }} ;;
  {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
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
  {{ encode('LR1',1) }}
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ scalar(first=true,imm=cr.norm_scalar) }} ;;
  MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
  {{ encode('LR1',2) }}
{% endmacro %}
{% if vector_stats %}
{# In the input layout, each lane is one token. Stream over channels
   to compute 128 token moments in parallel, one loaded row per word. #}
{% macro moment(square=false) %}
  SET LR5 CR0 ; SET LR6 LR12 ;;
  DEC LR6 2 ; LD.MULT{% if square %}.CYCLIC LR5 {{ cr.in0 }} LR0{% else %} R0 LR5 {{ cr.in0 }}{% endif %} ;;
  {% set load = 'LD.MULT.CYCLIC LR5 ' ~ cr.in0 ~ ' LR0' if square else 'LD.MULT R0 LR5 ' ~ cr.in0 %}
  {% set mult = 'MULT.RC.VS LR0 0 LR0 ' ~ full ~ ' ' ~ iq if square else 'MULT.VE LR0 CR1 0 LR0 ' ~ full ~ ' ' ~ iq %}
  {{ mult }} ; ACC.ADD.FIRST ; INC LR5 1 ; {{ load }} ;;
moment_{{ 'square' if square else 'mean' }}:
  {{ mult }} ; ACC.ADD ; INC LR5 1 ; {{ load }} ; BLT.S LR5 LR6 moment_{{ 'square' if square else 'mean' }} ;;
  {{ mult }} ; ACC.ADD ;;
  {{ average(vector=true) }}
{% endmacro %}
{% endif %}
 {% if false %}
 {# A Stockham transpose exchanges the low lane bit with the low row
    bit, rotating both coordinates by one bit per pass. Each loaded
    pair produces two rows, one from even lanes and one from odd lanes. #}
 SET LR14 CR0 ; SET LR15 CR0 ; SET LR2 CR0 ;;
 SET LR14 {{ cr.K }} ; INC LR15 64 ; INC LR2 128 ;;
 {% for i in range(6) %}ADD LR14 LR14 LR14 ;;{% endfor %}
 {% macro transpose_pass(id, src, dst, input_fmt, output_fmt, final=false) %}
 SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 INC LR6 2 ; SET LR7 LR2 ;;
 {% if not final %}SET LR8 LR15 ; DEC LR4 1 ;; DEC LR8 1 ;;{% endif %}
 transpose_chunk_{{ id }}:
 INC LR5 1 ; LD.MULT R0 LR3 {{ src }} ;;
 LD.MULT R1 LR5 {{ src }} ; DEC LR7 4 ;;
 {% macro pair(prefetch) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ input_fmt }} ; ACC.STRIDE 64 on off LR0 ; INC LR3 2 {% if not final %} ; INC LR4 1 ; INC LR8 1{% endif %} ;;
 MULT.VE LR2 CR1 0 LR0 {{ full }} {{ input_fmt }} ; ACC.STRIDE 64 on off LR6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ output_fmt }} {{ dst }} LR4 ; INC LR5 2 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ input_fmt }} ; ACC.STRIDE 64 on_inv off LR0{% if prefetch %} ; LD.MULT R0 LR3 {{ src }}{% endif %}{% if final %} ; ADD LR8 LR4 LR14{% endif %} ;;
 MULT.VE LR2 CR1 0 LR0 {{ full }} {{ input_fmt }} ; ACC.STRIDE 64 on_inv off LR6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ output_fmt }} {{ dst }} LR8
 {% if final %} ; ADD LR4 LR4 {{ cr.K }}{% endif %}{% if prefetch %} ; LD.MULT R1 LR5 {{ src }} ; DEC LR7 2 ; BLT.S CR0 LR7 transpose_pair_{{ id }}{% endif %} ;;
 {% endmacro %}
 transpose_pair_{{ id }}:
 {{ pair(true) }}
 {{ pair(false) }}
 {% if final %}SUB LR4 LR4 LR14 ;; INC LR4 1 ;{% else %}ADD LR4 LR4 LR15 ; ADD LR8 LR8 LR15 ;{% endif %} SET LR7 LR2 ; BLT.S LR3 LR12 transpose_next_{{ id }} ;;
 B transpose_done_{{ id }} ;;
 transpose_next_{{ id }}:
 DEC LR5 1 ; B transpose_chunk_{{ id }} ;;
 transpose_done_{{ id }}:
 {% endmacro %}
 SET LR0 CR0 ; SET LR4 CR0 ;;
 {{ transpose_pass('first', cr.in0, cr.out0, iq, iq) }}
 {% for id in range(1,6) %}
 SET LR4 CR0 ;;
 {{ transpose_pass(id, cr.out0 if id % 2 else cr.tmp, cr.tmp if id % 2 else cr.out0, iq, iq) }}
 {% endfor %}
 SET LR4 CR0 ;;
 {{ transpose_pass('last', cr.tmp, cr.out0, iq, iq, true) }}
 {% elif false %}
 {{ tiled_gather() }}
 {% elif false %}
 {# Gather one view row at a time; the final output overwrites this staging. #}
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
 SET LR13 CR0 ;;
gather_batch:
 SET LR8 LR6 ; SET LR7 CR0 ; SET LR11 {{ cr.geometry }}.L ;;
gather_row:
 SET LR4 LR8 ;;
 {% for chunk in range(chunks) %}{{ gather_chunk(chunk) }}{% endfor %}
 INC.MODP2 LR7 CR1 7 ; DEC LR11 1 ;;
 BNE LR7 CR0 gather_next ;;
 INC LR8 1 ;;
gather_next:
 BNE LR11 CR0 gather_row ;;
 ADD LR6 LR6 LR15 ; INC LR13 1 ;;
 BLT.S LR13 {{ cr.geometry }}.H gather_batch ;;
 {% endif %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
  {% if vector_stats %}
  {{ moment() }}
  {{ save(24,2) }}
  {{ moment(true) }}
  {# Subtract both pieces of the mean squared, clamp roundoff below
     zero, and retain a residual when storing the variance vector. #}
  {{ load_parts(24,2) }}
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR0') | replace('ACC.ADD','ACC.SUB') }} ;;
  {{ mac('LR0') | replace('ACC.ADD','ACC.SUB') }} ;;
  MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
  MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ;;
  {{ save(26,2) }}
   SET LR13 LR3 ; DEC LR12 1 ; SET LR7 LR15 ;;
   DEC LR7 8 ;;
  {% elif pipelined %}INC LR13 27 ;;{% endif %}
row_loop:
 {% if vector_stats %}
 ADD LR6 LR2 {{ cr.K }} ; SET LR9 LR15 ; SET LR5 LR2 ; LD.MULT R1 LR7 {{ cr.tmp }} ;;
 {% else %}
 ADD LR6 LR2 {{ cr.K }} ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% if channels % 128 %}
 DEC LR6 1 ;;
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
   SET LR1 LR13 ; SET LR5 LR2 ; SET LR9 LR15 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% else %}
 {{ average() }}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% endif %}
 {% if channels % 128 == 0 and not pipelined %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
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
    {% if loop.first %}{% if pipelined %}SUB LR7 LR15 CR1 ; {% endif %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
    {{ scalar(first=true,fmt=iq) }} {% if vector_stats and loop.first %}; SET LR1 LR15 ; SUB LR10 LR13 LR3 {% endif %}; INC LR7 2 ;;
   {% for slot in (slots[:1] if pipelined else slots) %}
  {% if vector_stats %}MULT.EE LR13 CR1 0 LR0 {{ full }} {{ q }}{% else %}MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }}{% endif %} ; ACC.SUB{% if vector_stats and chunk == 0 %} ; DEC LR1 6{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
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
   {% if vector_stats %}
    {# Broadcast the variance for this token before rsqrt, so its seed
       and Newton correction each get a per-token quantization scale.
       Keep the variance pieces in R0/R1 and use them directly in
       1 - (variance + epsilon) * seed^2, without re-encoding variance. #}
     SET LR5 LR2 ; SET LR11 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.epsilon }} LR8 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ; SET LR1 CR1 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
     MULT.RC.VE LR3 LR10 0 LR0 {{ full }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
     MULT.RC.VE LR4 LR10 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; SET LR1 CR1 ;;
    MULT.RC.VE LR3 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR4 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
    MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.epsilon }} ;;
    {{ scalar() }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ mac('LR0',true) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ scalar(first=true,imm=cr.norm_scalar) }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
   {% else %}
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
   {# Retain the leading piece for both cross terms, and square the residual in place. #}
   MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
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
 {{ average() }}
  {{ inverse_std() }}
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;
    {{ load_parts(0,2) }}
    {% endif %}
    {% endif %}
 {% macro output_body(chunk=0) %}
 {% if pipelined %}
   {# R0 enters with gamma's leading piece. Load each next operand after
      its predecessor's final use, and retire the output with the last bias. #}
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
    {% if chunk + 1 < chunks %}LD.MULT R0 LR11 {{ cr.gamma }} ;;{% endif %}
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
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if channels % 128 and chunk == (channels + 127) // 128 - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
   {% endif %}
 {% endfor %}
   INC LR5 1 ; INC LR11 1{% if (channels + 127) // 128 > 6 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
   output_loop:
   {% if pipelined %}LD.MULT R0 LR11 {{ cr.gamma }} ;;{% endif %}
  {% if (channels + 127) // 128 <= 6 %}{% for chunk in range((channels + 127) // 128) %}{{ output_body(chunk) }}{% endfor %}{% else %}{{ output_body() }}{% endif %}
 row_next:
  {% if vector_stats %}
   {# The final bias word advances the row and branches. #}
  {% else %}
  ADD LR2 LR6 CR1 ;;
  BLT.S LR2 LR12 row_loop ;;
  {% endif %}
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR11 LR12 ;;
 DEC LR11 1 ;;
 INC LR2 {{ 65 + 4 * chunks }} ;;
copy_output:
 LD.MULT R0 LR1 {{ cr.out0 }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR2 ;;
 INC LR1 1 ; INC LR2 1 ; BLT.S LR1 LR11 copy_output ;;
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;;
 {% for i in range(channels // 128) %}INC LR4 128 ;;{% endfor %}
 {% if channels % 128 %}INC LR4 {{ channels % 128 }} ;;{% endif %}
 {% for i in range(rows // 128) %}INC LR14 128 ;;{% endfor %}
 {% if rows % 128 %}INC LR14 {{ rows % 128 }} ;;{% endif %}
transpose_output_channel:
 SET LR7 CR0 ; SET LR2 LR6 ;;
transpose_output_block:
 SET LR1 LR2 ; SET LR8 CR0 ; SET LR15 CR0 ;;
 INC LR15 64 ; SUB LR10 LR14 LR7 ;;
 BLT.S LR15 LR10 transpose_limit_ready ;;
 SET LR15 LR10 ;;
transpose_limit_ready:
 DEC LR15 1 ;;
 INC LR1 {{ 65 + 4 * chunks }} ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 DEC LR8 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
transpose_output_row:
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.geometry }}.L ; INC LR8 1 ; ADD LR10 LR1 LR12 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ cr.geometry }}.L ; ADD LR1 LR1 {{ cr.K }} ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ; BLT.S LR8 LR15 transpose_output_row ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.geometry }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; SUB LR2 LR1 CR0 ;;
 INC LR9 1 ;;
 DEC LR2 {{ 65 + 4 * chunks }} ; BLT.S LR7 LR14 transpose_output_block ;;
 INC.MODP2 LR5 CR1 7 ; INC LR3 1 ;;
 BNE LR5 CR0 transpose_no_chunk ;;
 INC LR6 1 ;;
transpose_no_chunk:
 BLT.S LR3 LR4 transpose_output_channel ;;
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
  {% if rows > 128 %}SET LR14 {{ cr.geometry }}.L ;; ADD LR14 LR14 LR14 ;;{% endif %}
  INC LR5 2 ; {% if rows > 128 %}BLT.S LR13 LR14 blocked_chunk{% else %}BLT.S LR13 {{ cr.geometry }}.L blocked_chunk{% endif %} ;;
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
 BLT.S LR3 {{ cr.geometry }}.L transpose_channel ;;
 ADD LR13 LR13 LR9 ;;
  {{ next_tile() }}
  HALT ;;
{% endif %}
