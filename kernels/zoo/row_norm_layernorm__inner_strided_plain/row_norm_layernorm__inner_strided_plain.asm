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
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;; SET LR8 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 INC LR2 64 ;;
 SET LR13 CR0 ;; INC LR13 {{ (channels + 127) // 128 }} ;;
 DEC LR13 1 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 {# Gather four logical rows per tile, and reuse each tile four times. #}
 SET LR10 LR8 ;; INC.MODP2 LR10 CR0 2 ;; BNZ LR10 unpack_tiles ;;
 SET LR13 LR8 ; SET LR4 CR0 ; SET LR15 CR0 ;; INC LR15 128 ;;
tile_div:
 BLT.S LR13 LR15 tile_div_done ;;
 SUB LR13 LR13 LR15 ; INC LR4 1 ; B tile_div ;;
tile_div_done:
 SET LR0 CR0 ; SET LR1 {{ cr.bytes0123 }} ; SET LR6 CR0 ;;
 ADDB LRD0 LR13 ; INC LR6 80 ; SET LR14 CR0 ;;
 INC LR14 91 ; SET LR11 {{ cr.bytes0123 }} ; SET LR9 CR0 ;;
 ADDBI LRD10 36 ; INC LR9 15 ; SET LR7 CR0 ;;
tile_begin:
 SET LR2 CR0 ; SET LR3 {{ cr.bytesdest }} ; SET LR10 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 {% for h in range(2) %}
tile_scatter_{{h}}:
 MULT.VE LR7 CR1 0 LR7 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR4 11 ; INC LR10 1 ; BLT.S LR1 LR11 tile_no_carry_{{h}} ;;
 ADDBI LRD0 -36 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADDBI LRD2 2 ; BLT.S LR10 LR9 tile_scatter_{{h}} ;;
 B tile_last_{{h}} ;;
tile_no_carry_{{h}}:
 ADDBI LRD0 92 ; ADDBI LRD2 2 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR10 LR9 tile_scatter_{{h}} ;;
tile_last_{{h}}:
 MULT.VE LR7 CR1 0 LR7 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR4 11 ; BLT.S LR1 LR11 tile_last_no_carry_{{h}} ;;
 ADDBI LRD0 -36 ; INC LR4 1 ; B tile_half_done_{{h}} ;;
tile_last_no_carry_{{h}}:
 ADDBI LRD0 92 ;;
tile_half_done_{{h}}:
 {% if not loop.last %}SET LR10 CR0 ; ADDBI LRD2 34 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;{% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR6 ;;
 INC LR6 1 ; BLT.S LR6 LR14 tile_begin ;;
unpack_tiles:
 SET LR13 LR8 ; SET LR6 CR0 ; SET LR14 CR0 ;; SET LR5 CR0 ; SET LR0 CR0 ;;
 INC.MODP2 LR13 CR0 2 ; INC LR6 64 ; INC LR14 66 ;; INC LR5 80 ;;
 {% for r in range(4) %}
 {% if r < 3 %}BNZ LR13 unpack_skip_{{r}} ;;{% endif %}
unpack_chunk_{{r}}:
 SET LR10 LR5 ; SET LR11 CR0 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% for j in range(4) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.STRIDE 32 {{ 'on_inv' if r%2 else 'on' }} {{ 'on_inv' if r//2 else 'on' }} LR11 {% if not loop.last %}; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }}{% else %}; ACTIVATE.QUANTIZE identity {{full}} {{iq}} {{cr.tmp}} LR6{% endif %}{% if not loop.first %}; INC LR11 1{% endif %} ;;
 {% endfor %}
 INC LR6 1 ; INC LR5 4 ; BLT.S LR6 LR14 unpack_chunk_{{r}} ;;
 B unpack_done ;;
 {% if r < 3 %}unpack_skip_{{r}}: DEC LR13 1 ;;{% endif %}
 {% endfor %}
unpack_done:
 SET LR2 CR0 ;; INC LR2 64 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;; SET LR14 CR0 ; SET LR15 CR0 ;; INC LR13 {{ (channels + 127) // 128 }} ;;
 INC LR3 128 ; INC LR4 255 ; DEC LR13 1 ;; INC LR14 9 ; INC LR15 32 ;;
 INC LR4 1 ;;
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if channels == 384 %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR9 LR15 ; SET LR7 LR15 ;;
 {% else %}
 sum_loop:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 MULT.VE LR0 CR1 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {{ average() }}
 {% if channels == 384 %}
 {# Two mean pieces suffice for the 384-channel path. #}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; DEC LR7 1 ; SET LR5 LR2 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 {% else %}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
 {% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
  LD.MULT R0 LR5 {{ cr.tmp }} ; INC LR7 2 ;;
 {{ scalar(first=true,fmt=iq) }} ;;
 {% for slot in slots[:2] %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1 ;;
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
 variance_start:
 SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }}{% if channels == 384 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% if channels == 384 %}{% for chunk in range(3) %}
 {# The residual is retained for output; only the leading piece is squared. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 2{% if chunk < 2 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
 variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% endfor %}
 {% endif %}
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
  {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  {% if channels == 384 %}
   {# AAQ already rounded the seed to q; re-encoding it gives a zero residual. #}
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
  {% else %}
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
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;
   {{ load_parts(0,2) }}
   {% endif %}
 {% macro output_body() %}
 SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
  {% for i in range(2) %}
   {% if channels == 384 %}
   {{ mac('LR4',loop.first) }}
    {% if loop.first %} ; LD.MULT R0 LR10 {{ cr.gamma }} ; INC LR10 {{ (channels + 127) // 128 }}
    {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% else %}
   {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% else %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% if not loop.last %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR10 {{ cr.K }} ;;{% endif %}
   {% if loop.last %}{{ mac('LR3') }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;{% endif %}
   {% endif %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {% for i in range(2) %}
  {% for reg in (['R1','R0'] if i == 0 or channels != 384 else ['R1']) %}
  MULT.RC.VV LR3 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
  {% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% elif loop.last and i == 1 %} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
  {% for i in range(2) %}
  {% if loop.last %}ADD LR10 LR8 LR8 ;; ADD LR10 LR10 LR8 ;; ADD LR10 LR10 LR11 ;;{% endif %}
  {{ scalar() }}{% if not loop.last %} ; INC LR10 {{ (channels + 127) // 128 }} ; LD.MULT R0 LR10 {{ cr.beta }}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% else %}
 INC LR5 1 ; INC LR11 1{% if channels != 384 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
 {% if channels == 384 %}
 {% for chunk in range(3) %}{{ output_body() }}{% endfor %}
 {% else %}
 output_loop:
 {{ output_body() }}
 {% endif %}
row_next:
 INC LR8 1 ;;
 BLT.S LR8 LR12 row_loop ;;
 HALT ;;
