{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set last_chunk = cr.chunk_meta ~ '.L' %}
{% set centered_base = cr.chunk_meta ~ '.H' %}
{% set rem = rows % 128 %}
{% set group = 64 if rem % 64 == 0 else 32 if rem % 32 == 0 else 16 if rem % 16 == 0 else 8 if rem % 8 == 0 else 4 %}
{% set period = 128 // group %}
{% set ring = rem != 0 and rem % 4 == 0 %}
{% set paired = ring and channels % 128 == 0 %}
{% set k = (channels + 127) // 128 %}
{# Each group of starting lanes shares a rotation of the carry schedule. #}
{% macro gather_dispatch(lo,hi) %}
 {% if hi - lo == 1 %}
  {% for p in range(period) %}
   {% if p * rem % 128 == lo * group %}
    INC LR10 {{ rows // 128 + ((lo * group + rem) // 128) }} ; LD.MULT R0 LR10 {{ cr.in0 }} ; B gather_phase_{{ (p+1) % period }} ;;
   {% endif %}
  {% endfor %}
 {% else %}
  {% set mid = (lo + hi) // 2 %}
  SET LR9 CR0 ;;
  INC LR9 {{ mid * group }} ;;
  BGE.S {{ 'LR15' if paired else 'LR11' }} LR9 gather_dispatch_{{ mid }} ;;
  {{ gather_dispatch(lo,mid) }}
 gather_dispatch_{{ mid }}:
  {{ gather_dispatch(mid,hi) }}
 {% endif %}
{% endmacro %}
{% macro unpack_tile(parity,ptr) %}
 LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.STRIDE 16 {{ parity }} off LR0 ; INC {{ ptr }} 1 ; LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.STRIDE 16 {{ parity }} off LR1 ; INC {{ ptr }} 1
{% endmacro %}
{% macro unpack(parity) %}
 SET LR0 CR0 ; SET LR1 CR1 ; SET LR5 CR0 ;;
 INC LR1 1 ; INC LR5 64 ; SET LR10 CR0 ;;
 INC LR10 {{ 64 + k }} ; SET LR7 CR0 ;;
 INC LR7 {{ 63 + k }} ; SET LR11 LR10 ;;
 INC LR11 {{ 2 * k }} ;;
unpack_{{ parity }}:
 {{ unpack_tile(parity,'LR10') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR5 ;;
 {{ unpack_tile(parity,'LR11') }} ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR5 ; BNE LR5 LR7 unpack_next_{{ parity }} ;;
 B normalize_row ;;
unpack_next_{{ parity }}:
 INC LR5 1 ; B unpack_{{ parity }} ;;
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
 SET LR5 CR0 ; SET LR9 {{ centered_base }} ;;
 INC LR5 64 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% macro gather_fast_step(label, first=false) %}
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR10 {{ rows // 128 + 1 }} ; DEC LR11 {{ 128 - rows % 128 }}{% if not first %} ; ADDBI LRD4 1{% endif %} ; LD.MULT R0 LR10 {{ cr.in0 }} ; BGE.S LR11 LR14 {{ label }} ;;
 INC LR11 128 ; DEC LR10 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
{{ label }}:
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 CR0 ; SET LR15 CR0 ;;
row_loop:
  {# LR13 and LR15 track the source row and lane of channel zero. #}
 {% if paired %}
 {# Gather two neighbouring rows into interleaved 64-channel tiles. The
    even starting lane and even channel stride keep each pair in one load. #}
 SET LR6 CR0 ; SET LR7 CR0 ; SET LR11 LR13 ;;
 INC LR6 {{ 64 + k }} ; INC LR7 {{ 2 * k }} ; SET LR14 CR0 ;;
 {% for i in range((rows // 2 + 254) // 255) %}
 INC LR14 {{ [255, rows // 2 - 255 * i] | min }} ;;
 {% endfor %}
 SET LR9 {{ cr.pair_lanes }} ;;
 ADDBI LRD8 122 ;;
 SET LR3 LR9 ; SET LR8 CR0 ;;
 gather_chunk:
 SET LR0 {{ cr.pair_lanes }} ; SET LR1 {{ cr.pair_lanes }} ; SET LR4 {{ cr.pair_lanes }} ;;
 ADDB LRD0 LR15 ; SET LR5 {{ cr.pair_lanes }} ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
 MULT.VE LR8 CR1 0 LR8 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 6 ;;
 {{ gather_dispatch(0,period) }}
 {% for p in range(period) %}
  {% set prev = (p - 1) % period %}
  {% set carry = (p * rem % 128 + rem) // 128 %}
 gather_phase_{{ p }}:
  MULT.VE LR8 CR1 0 LR8 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 6 ; ADDBI LRD0 {{ rem - 128 * ((prev * rem % 128 + rem) // 128) }} ; ADDBI LRD4 2 ; INC LR10 {{ rows // 128 + carry }} ; LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR5 LR3 gather_pair_final ;;
 {% endfor %}
 B gather_phase_0 ;;
 gather_pair_final:
 SET LR0 {{ cr.pair_lanes }} ; SET LR1 {{ cr.pair_lanes }} ; SET LR9 CR0 ;;
 INC LR9 {{ rem }} ;;
 BLT.S LR15 LR9 gather_pair_final_wrap ;;
 ADDB LRD0 LR15 ;;
 ADDBI LRD0 {{ -rem }} ; B gather_pair_final_store ;;
 gather_pair_final_wrap:
 ADDB LRD0 LR15 ;;
 ADDBI LRD0 {{ 128 - rem }} ;;
 gather_pair_final_store:
 MULT.VE LR8 CR1 0 LR8 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 6 ; ADDBI LRD4 2 ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR6 ; ADD LR11 LR11 LR14 ; DEC LR7 1 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ; SET LR9 LR6 ;;
 MULT.VE LR8 CR1 0 LR8 {{ full }} {{ iq }} ; ACC.SUB ; INC LR9 {{ 2 * k }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR9 ;;
 INC LR6 1 ; BNE LR7 CR0 gather_chunk ;;
 {{ unpack('on') }}
 unpack_odd:
 {{ unpack('on_inv') }}
 normalize_row:
 {% else %}
 {% if ring %}
 SET LR6 CR0 ; SET LR7 {{ last_chunk }} ; SET LR1 LR13 ;;
 INC LR6 63 ; INC LR7 1 ; SET LR14 CR0 ;;
 INC LR14 {{ rem }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
 SET LR3 CR0 ;;
 {% for i in range((rows + 254) // 255) %}
 INC LR3 {{ [255, rows - 255 * i] | min }} ;;
 {% endfor %}
 ADDBI LRD8 125 ;;
 gather_chunk:
 SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR10 LR1 ; SET LR11 LR15 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
 {# Scatter lane zero before the schedule starts incrementing the destination. #}
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ;;
 {{ gather_dispatch(0,period) }}
 {# Each phase has a fixed source-row increment. The branch reads the old
    destination counter: at 125, scatter 126 and preload the last channel. #}
 {% for p in range(period) %}
 gather_phase_{{ p }}:
  MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC.MODP2 LR11 LR14 7 ; ADDBI LRD4 1 ; INC LR10 {{ rows // 128 + ((p * rem % 128 + rem) // 128) }} ; LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR4 LR8 gather_ring_final ;;
 {% endfor %}
 B gather_phase_0 ;;
 gather_ring_final:
 {# Do not preload beyond this chunk; this may be the final input channel. #}
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC.MODP2 LR11 LR14 7 ; ADDBI LRD4 1 ;;
 {% else %}
 SET LR6 CR0 ; SET LR7 {{ last_chunk }} ; SET LR14 CR0 ;;
 INC LR6 63 ; INC LR7 1 ; INC LR14 {{ 128 - rows % 128 }} ;;
 SET LR10 LR13 ; SET LR11 LR15 ;;
gather_chunk:
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 {% if rows % 128 > 64 %}
 SET LR4 CR0 ; SET LR5 CR0 ; INC LR3 7 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
 INC LR11 {{ 128 - rows % 128 }} ; INC LR14 {{ 128 - rows % 128 }} ;;
 {{ gather_fast_step('gather_fast_loop', true) }}
 {% for i in range(16) %}{{ gather_fast_step('gather_fast_loop_' ~ i) }}{% endfor %}
 DEC LR3 1 ; BNE LR3 CR1 gather_fast_loop ;;
 {% for i in range(13) %}{{ gather_fast_step('gather_fast_end_' ~ i) }}{% endfor %}
 {# Resolve the final load address before issuing it: the predicted carry
    can otherwise read one row beyond the input allocation. #}
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR10 {{ rows // 128 + 1 }} ; DEC LR11 {{ 128 - rows % 128 }} ; ADDBI LRD4 1 ; BGE.S LR11 LR14 gather_safe_load ;;
 INC LR11 128 ; DEC LR10 1 ;;
 gather_safe_load:
 LD.MULT R0 LR10 {{ cr.in0 }} ;;
 MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR10 {{ rows // 128 + 1 }} ; DEC LR11 {{ 128 - rows % 128 }} ; ADDBI LRD4 1 ;;
 DEC LR11 {{ 128 - rows % 128 }} ; DEC LR14 {{ 128 - rows % 128 }} ;;
 BGE.S LR11 CR0 gather_fast_final ;;
 INC LR11 128 ; DEC LR10 1 ;;
gather_fast_final:
 {% else %}
 SET LR4 CR0 ; SET LR5 CR0 ; INC LR3 127 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
gather_element:
  MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR10 {{ rows // 128 }} ; DEC LR3 1{% if rows % 128 %} ; BLT.S LR11 LR14 gather_no_carry{% endif %} ;;
  {% if rows % 128 %}
   DEC LR11 {{ 128 - rows % 128 }} ; INC LR10 1 ; BNE LR3 CR0 gather_element ; ADDBI LRD4 1 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
   B gather_last ;;
gather_no_carry:
  {% endif %}
  BNE LR3 CR0 gather_element ; ADDBI LRD4 1{% if rows % 128 %} ; INC LR11 {{ rows % 128 }}{% endif %} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
 gather_last:
  MULT.EE LR11 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR10 {{ rows // 128 }} ;;
  {% if rows % 128 %}
  INC LR11 {{ rows % 128 }} ; BLT.S LR11 LR14 gather_final_no_carry ;;
  DEC LR11 128 ; INC LR10 1 ;;
  gather_final_no_carry:
  NOP ;;
  {% endif %}
 {% endif %}
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR6 ; INC LR6 1 ; DEC LR7 1{% if ring %} ; ADD LR1 LR1 LR3{% endif %} ; BNE LR7 CR1 gather_chunk ;;
 {% endif %}
 SET LR0 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR14 CR0 ; SET LR6 {{ last_chunk }} ; SET LR5 CR0 ;;
 INC LR14 9 ; INC LR6 64 ; INC LR5 64 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
sum_loop:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 BLT.S LR5 LR6 sum_loop ;;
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
 {{ average() }}{{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 {{ centered_base }} ;;
 DEC LR7 1 ;;
 {% endif %}
center_loop:
 LD.MULT R0 LR5 {{ cr.tmp }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;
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
 SET LR5 CR0 ; SET LR9 {{ centered_base }} ; {{ scalar(first=true,imm='CR0') }} ;;
 INC LR5 64 ;;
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
 LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR10 CR1 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.epsilon }} LR3 ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
 {{ encode('LR1',2) }}
 ADD LR6 LR2 {{ last_chunk }} ; SET LR5 LR2 ; SET LR9 {{ centered_base }} ;;
 SET LR11 CR0 ;;
 {{ load_parts(0,2) }}
output_loop:
 SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
 {% for i in range(3) %}
 {{ mac('LR0',loop.first) }}{% if loop.last %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% if i < 2 %}INC LR10 1 ;; {{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR10 {{ last_chunk }} ;;{% endif %}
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
 {% if not loop.last %}INC LR10 1 ;;{% endif %}{{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ last_chunk }} ; LD.MULT R0 LR10 {{ cr.beta }}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% else %}
 INC LR5 1 ; INC LR11 1 ; BLT.S LR5 LR6 output_loop ;;
 {% endif %}
row_next:
 {% if paired %}
 ADD LR2 LR6 CR1 ; DEC LR12 1 ; SET LR14 CR0 ;;
 INC LR14 128 ;;
 BGE.S LR15 LR14 pair_next ;;
 INC LR15 128 ; B unpack_odd ;;
 pair_next:
 DEC LR15 126 ;;
 BLT.S LR15 LR14 pair_lane_ready ;;
 DEC LR15 128 ; INC LR13 1 ;;
 pair_lane_ready:
 BNE LR12 CR0 row_loop ;;
 {% else %}
 ADD LR2 LR6 CR1 ; INC LR15 1 ; DEC LR12 1 ;;
 SET LR14 CR0 ;;
 INC LR14 128 ;;
 BLT.S LR15 LR14 row_lane_ready ;;
 DEC LR15 128 ; INC LR13 1 ;;
 row_lane_ready:
 BNE LR12 CR0 row_loop ;;
 {% endif %}
 HALT ;;
