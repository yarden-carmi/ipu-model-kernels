{% set affine_q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set packed_q = cr.phase_limit ~ '.H' %}
{% set q = packed_q %}
{% set row_q = iq %}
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
 {% set compact = in0_d0 == 1 and channels % 128 == 0 %}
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
 {% if in0_d0 == 1 and out0_d0 == 1 and rows % 4 == 0 and channels % 128 == 0 %}
 {% set phased = rows % 8 == 4 %}
 {# Transpose four adjacent view rows together. The input stride is a
    multiple of four, so all four lanes always share a memory row. #}
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
 SET LR10 CR0 ;; INC LR10 128 ;;
 {% if phased %}
 SET LR15 CR0 ;; DEC LR15 1 ;;
 {% endif %}
 {% for span in range(2 if phased and rows % 128 else 1) %}
 {% if phased %}
 tile_phase_{{ span }}:
 SET LR7 CR0 ; SET LR11 LR15 ;;
 {% endif %}
 tile_gather_{{ span }}:
 SET LR5 LR7 ; SET LR9 CR0{% if not phased %} ; SET LR4 LR8{% endif %} ;;
 {% if phased %}
 SET LR10 CR0 ; SET LR12 LR7 ; SET LR2 CR0 ;;
 {% for offset in range(0, 31 * rows // 128, 255) %}
 INC LR12 {{ [255, 31 * rows // 128 - offset] | min }} ;;
 {% endfor %}
 INC LR2 {{ rows % 128 }} ;;
 BLT.S LR8 LR2 tile_start_{{ span }} ;;
 INC LR12 1 ;;
 tile_start_{{ span }}:
 NOP ;;
 {% endif %}
 {% if phased %}
  {# With the lane phase fixed, consecutive blocks have identical gather
     control flow. The last physical block only covers the first span. #}
 {% macro phased_group(group) %}
 SET LR3 LR13 ; SET LR1 LR14 ; SET LR5 LR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
 SET LR2 CR0 ;;
 ADDB LRD0 LR8 ;;
 SET LR0 LR5 ; SET LR5 LR12 ; INC LR2 {{ rows % 128 }} ;;
 BLT.S LR8 LR2 tile_src_{{ span }}_{{ group }} ;;
 SUB LR1 LR1 LR0 ;;
 tile_src_{{ span }}_{{ group }}:
  {# Walk channels backwards. LR1 holds the packed source lanes one step
     behind; a wrap subtracts 128 from all four bytes and corrects the
     speculative row address. The final load is deferred to stay in bounds. #}
  {% for i in range(32) %}
    MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADD LR1 LR1 LR4{% if i %} ; ADDBI LRD2 {{ -34 if i == 16 else -2 }}{% endif %}{% if not loop.last %}{% if i != 30 %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ; DEC LR5 {{ rows // 128 + 1 }} ; BLT.S LR1 LR6 tile_phase_done_{{ span }}_{{ group }}_{{ i }}{% endif %} ;;
    {% if not loop.last %}
    SUB LR1 LR1 LR0 ; INC LR5 1{% if i != 30 %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
 tile_phase_done_{{ span }}_{{ group }}_{{ i }}:
    {% if i == 30 %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
    {% endif %}
 {% endfor %}
 {% for offset in range(0, rows // 4, 255) %}
 INC LR12 {{ [255, rows // 4 - offset] | min }}{% if loop.first %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR9{% endif %}{% if loop.last %} ; INC LR9 1 ; BLT.S LR9 {{ cr.phase_limit }}.L tile_group_{{ span }}{% endif %} ;;
 {% endfor %}
  {% endmacro %}
 tile_group_{{ span }}:
   {{ phased_group(0) }}
  {% else %}
tile_group:
 SET LR3 LR13 ; SET LR2 CR0 ; SET LR6 CR0 ;;
tile_channel:
 SET LR1 LR14 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 ADDB LRD0 LR4 ;;
 SET LR0 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR6 1 ; INC LR5 {{ rows // 128 }}{% if rows % 128 %} ; INC LR4 {{ rows % 128 }}{% endif %} ;;
 {% if rows % 128 %}
 BLT.S LR4 LR10 tile_no_carry ;;
 SUB LR4 LR4 LR10 ; INC LR5 1 ;;
tile_no_carry:
 {% endif %}
 ADDBI LRD2 1 ;;
 SET LR0 CR0 ;; INC LR0 32 ;; BLT.S LR6 LR0 tile_channel ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR9 ; SET LR0 CR0 ;;
 {% endif %}
 {% if not phased %}INC LR9 1 ; INC LR0 {{ channels // 32 }} ;; BLT.S LR9 LR0 tile_group ;;{% endif %}

 {# Each microtile contains four contiguous 32-channel slices. Stitch
    four slices into each 128-lane row without changing its lane order. #}
 SET LR9 CR0{% if not phased %} ; SET LR4 CR0{% endif %} ;;
 {% if phased %}
 {# The reshape stores the four rows in the four parity classes of a
    4x32 grid. Double decimation extracts 32 contiguous channels at once. #}
 {% for v in ['on','on_inv'] %}
 {% for h in ['on','on_inv'] %}
 SET LR5 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
 LD.MULT R0 LR5 {{ cr.tmp }} ; DEC LR2 1 ;;
 tile_unpack_{{ span }}_{{ v }}_{{ h }}:
 {% for part in range(4) %}
 MULT.VE LR9 CR1 0 LR9 {{ full }} {{ iq }} ; ACC.STRIDE 32 {{ h }} {{ v }} LR2 ; INC LR5 1 ; INC LR2 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ row_q }} {{ cr.out0 }} LR11 ; INC LR11 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ; BLT.S LR5 {{ cr.phase_limit }}.L tile_unpack_{{ span }}_{{ v }}_{{ h }} ;;
 {% endfor %}
 {% endfor %}
 {% else %}
tile_unpack_row:
 SET LR5 CR0 ; SET LR6 CR0 ;;
 INC LR6 {{ channels // 128 - 1 }} ;;
 tile_unpack_chunk:
 SET LR2 LR14 ; SET LR3 LR15 ;;
 {% for group in range(4) %}
 SET LR0 LR14 ; SET LR1 LR15{% if loop.first %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
 ADDB LRD0 LR4 ;;
 {% for part in range(4) %}
 MULT.VE LR9 CR1 0 LR9 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0{% if part or group %} ; ADDBI LRD2 {{ 2 if phased else 8 }}{% endif %}{% if part %} ; ADDBI LRD0 8{% endif %}{% if part == 3 %} ; INC LR5 1{% if group < 3 %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR11 ; DEC LR6 1 ;;
 INC LR11 1 ; BGE.S LR6 CR0 tile_unpack_chunk ;;
 INC LR4 32 ;; BLT.S LR4 LR10 tile_unpack_row ;;
 {% endif %}
 {% if phased %}
 INC LR7 1 ; SET LR2 CR0 ;;
 {% for offset in range(0, 31 * (channels // 32), 255) %}
 INC LR11 {{ [255, 31 * (channels // 32) - offset] | min }} ;;
 {% endfor %}
 INC LR2 {{ rows // 128 + (1 if span == 0 and rows % 128 else 0) }} ;;
 BLT.S LR7 LR2 tile_gather_{{ span }} ;;
 INC LR8 4 ; INC LR15 {{ channels // 32 }} ; SET LR2 CR0 ;;
 INC LR2 {{ rows % 128 if span == 0 else 128 }} ;;
 BLT.S LR8 LR2 tile_phase_{{ span }} ;;
 {% else %}
 INC LR8 4 ;; BLT.S LR8 LR10 tile_next ;;
 SET LR8 CR0 ; INC LR7 1 ;;
tile_next:
 BLT.S LR11 LR12 tile_gather_{{ span }} ;;
 {% endif %}
 {% endfor %}
 {% else %}
 {# Gather the transposed view from the packed input into output rows. #}
 SET LR9 CR0 ;;
 {% for b in range(out0_d0) %}
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
 {% if b %}INC LR7 {{ b }} ;;{% endif %}
 {% for _ in range(out0_d1 // 255) %}INC LR11 255 ;;{% endfor %}
 {% if out0_d1 % 255 %}INC LR11 {{ out0_d1 % 255 }} ;;{% endif %}
 gather_row_{{ b }}:
 SET LR4 LR8 ;;
 {% for chunk in range((channels + 127) // 128) %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 {% if out0_d0 == 4 and rows == 64 %}
   SET LR6 LR7 ; INC LR10 {{ ([128, channels - chunk * 128] | min) // 2 - 1 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
   INC LR6 64 ;;
  gather_{{ b }}_{{ chunk }}:
   MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 1 ;;
   MULT.EE LR6 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
   ADDBI LRD2 1 ; DEC LR10 1 ; BNE LR10 CR0 gather_{{ b }}_{{ chunk }} ;;
  {% elif out0_d0 == 4 and rows % 128 == 0 %}
  INC LR10 {{ ([128, channels - chunk * 128] | min) - 3 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
  MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 gather_{{ b }}_{{ chunk }}:
  MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADDBI LRD2 1 ; DEC LR10 1 ; BNE LR10 CR0 gather_{{ b }}_{{ chunk }} ;;
  MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ; ADDBI LRD2 1 ;;
 {% else %}
 {# Walk the affine view with a lane carry, including the last partial chunk. #}
 SET LR6 LR7 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 SET LR13 CR0 ;;
 INC LR13 128 ; INC LR10 {{ [128, channels - chunk * 128] | min }} ;;
 gather_generic_{{ b }}_{{ chunk }}:
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 MULT.EE LR6 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7{% if rows // 128 %} ; INC LR4 {{ rows // 128 }}{% endif %}{% if rows % 128 %} ; INC LR6 {{ rows % 128 }}{% endif %} ;;
 {% if rows % 128 %}
 BLT.S LR6 LR13 gather_generic_next_{{ b }}_{{ chunk }} ;;
 SUB LR6 LR6 LR13 ; INC LR4 1 ;;
 gather_generic_next_{{ b }}_{{ chunk }}:
 {% endif %}
 ADDBI LRD2 1 ; DEC LR10 1 ;; BNE LR10 CR0 gather_generic_{{ b }}_{{ chunk }} ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ tail if chunk == (channels + 127) // 128 - 1 and channels % 128 else full }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 1 ;;
 {% endfor %}
 INC LR7 {{ out0_d0 }} ; DEC LR11 1 ;;
 SET LR10 CR0 ;; INC LR10 128 ;;
 BLT.S LR7 LR10 gather_next_{{ b }} ;;
 DEC LR7 128 ; INC LR8 1 ;;
 gather_next_{{ b }}:
 BNE LR11 CR0 gather_row_{{ b }} ;;
 {% endfor %}
 {% endif %}
 {% if rows % 8 == 4 and in0_d0 == 1 and out0_d0 == 1 and channels % 128 == 0 %}
 SET LR12 CR0 ;;
 {% for offset in range(0, rows * (channels // 128), 255) %}
 INC LR12 {{ [255, rows * (channels // 128) - offset] | min }} ;;
 {% endfor %}
 {% endif %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {# Keep the external affine tensors in their accepted format. The gamma
    planes are locally re-encoded once to share the internal math format. #}
 SET LR5 CR0 ; SET LR9 CR0 ;;
 INC LR9 48 ; LD.MULT R0 LR5 {{ cr.gamma }} ;;
 {% for i in range(2 * ((channels + 127) // 128)) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ affine_q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.gamma }}{% endif %} ;;
 INC LR9 1 ;;
 {% endfor %}
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 CR0 ;; INC LR13 {{ (channels + 127) // 128 - 1 }} ;;
 SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 {% if channels != 384 %}{{ scalar(first=true,imm='CR0',fmt=iq) }} ;;{% endif %}
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 {{ cr.half if channels == 384 else 'CR1' }} 0 LR0 {{ full }} {{ row_q }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if channels == 384 %}
   MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ row_q }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ; SET LR9 LR15 ; SET LR7 LR15 ;;
 {% else %}
 sum_loop:
   MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
  BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 MULT.VE LR0 {{ cr.half if channels == 384 else 'CR1' }} 0 LR0 {{ last_ds }} {{ row_q }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {% if channels == 384 %}
 ACTIVATE.QUANTIZE identity {{ tail }} {{ packed_q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.epsilon }} LR4 ; SET LR7 LR15 ;;
 LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR5 LR2 ;;
 {% else %}
 {{ average() }}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1{% if compact %} ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %} ;;
 {% endif %}
 {% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
  {% if loop.first %}LD.MULT R0 LR5 {{ cr.out0 }} ;;{% endif %}
   {{ scalar(first=true,fmt=row_q) }} ; INC LR7 {{ 1 if loop.first else 2 }} ;;
   MULT.EE LR3 CR1 0 LR0 {{ full }} {{ packed_q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
  {% macro center_body(last=false) %}
   {% if not compact %}LD.MULT R0 LR5 {{ cr.out0 }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }}{% if compact %} ; INC LR7 2{% endif %} ;;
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
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1{% if compact and not last %} ; LD.MULT R0 LR5 {{ cr.out0 }}{% elif not compact %} ; BLT.S LR5 LR6 center_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
 {% if compact %}
 {% for chunk in range(channels // 128) %}{{ center_body(loop.last) }}{% endfor %}
 {% else %}
 center_loop:
 {{ center_body() }}
 {% endif %}
 {% endif %}
 variance_start:
 {% if channels != 384 %}SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;{% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0 ; LD.MULT R0 LR0 {{ cr.epsilon }}{% endif %} ;;
 {% endfor %}{% else %}
 variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 {% if compact %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 2 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
  MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% endfor %}
 {% endif %}
 {% endif %}
 {% if channels == 384 %}
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE rsqrt {{ tail }} {{ q }} {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR5 LR2 ; SET LR9 LR15 ; INC LR11 48 ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR14 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR4 ; SET LR10 LR11 ;;
 {% else %}
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
  {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1{% if channels == 384 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %} ;;
    {% if compact %}
    SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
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
    {% endif %}
 {% macro output_body(chunk=0) %}
 {% if channels != 384 %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif chunk %}SET LR10 LR11 ;;{% endif %}
  {% for i in range(2) %}
    {% if channels == 384 %}
    {{ mac('LR4',loop.first) }}
    {% if loop.first %} ; LD.MULT R0 LR10 {{ cr.tmp }} ; INC LR10 {{ (channels + 127) // 128 }}
   {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
    {% elif compact %}
     {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; INC LR10 {{ (channels + 127) // 128 }} ;; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% else %}
   {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% else %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% if not loop.last %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; INC LR10 {{ (channels + 127) // 128 }} ;;{% endif %}
   {% if loop.last %}{{ mac('LR3') }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;{% endif %}
   {% endif %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {% for i in range(2) %}
  {% for reg in (['R1','R0'] if i == 0 or channels != 384 else ['R1']) %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
  {% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% elif loop.last and i == 1 %} ; INC LR9 1{% if channels == 384 %} ; DEC LR10 {{ 48 + (channels + 127) // 128 }}{% else %} ; SET LR10 LR11{% endif %} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
  {% for i in range(2) %}
  {{ scalar(fmt=affine_q) }}{% if not loop.last %} ; INC LR10 {{ (channels + 127) // 128 }} ; LD.MULT R0 LR10 {{ cr.beta }}{% if channels == 384 and chunk %} ; INC LR5 1{% if chunk == 2 %} ; ADD LR2 LR6 CR1{% endif %}{% endif %}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if channels == 384 %}{% if chunk < 2 %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }}{% else %} ; BLT.S LR2 LR12 row_loop{% endif %}{% endif %}{% endif %} ;;
 {% endfor %}
 {% if channels == 192 %}
 {{ store(tail if chunk == 1 else full) }}
 {% if chunk == 0 %}INC LR5 1 ; INC LR11 1 ;;{% endif %}
 {% elif channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% elif channels != 384 %}
 INC LR5 1 ; INC LR11 1{% if channels != 384 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
 {% if channels == 384 %}
 {% for chunk in range(3) %}{{ output_body(chunk) }}{% endfor %}
 {% elif channels == 192 %}
 {% for chunk in range(2) %}{{ output_body(chunk) }}{% endfor %}
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
     {% else %}
 output_loop:
 {{ output_body() }}
 row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 {% endif %}
 HALT ;;
