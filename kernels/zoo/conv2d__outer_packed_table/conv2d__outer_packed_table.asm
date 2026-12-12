{# The stencil accumulates in the consumer's channel order. Depthwise
   taps are vector products; grouped taps broadcast one input channel. #}
{% set dw = cin == cout == groups %}
{% set widepack = dw and cin % 128 == 0 %}
{% set ip = 2 if widepack else 1 if dw and cin % 16 else [1,128//cin]|max %}
{% set chunks = (cin+127)//128 %}
{% set pitch = (ip*cin+127)//128 %}
{% set blocks = (cout+127)//128 %}
{% set digits = 6 if stride == 2 and dw else 3 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
{% macro imm(r,v) %}
    SET {{r}} CR0 ;;
    {% for b in range(v.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (v // 2**b) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro scale(r,tmp,k) %}
    {% if k != 1 %}
    SET {{tmp}} {{r}} ; SET {{r}} CR0 ;;
    {% for b in range(k.bit_length()) %}
    {% if (k // 2**b) % 2 %}ADD {{r}} {{r}} {{tmp}} ;;{% endif %}
    {% if not loop.last %}ADD {{tmp}} {{tmp}} {{tmp}} ;;{% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}

{% macro bias() %}
    SET LR13 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro activate() %}
    {% if dw and act_out0 == 'silu' %}
    LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
    {% endif %}
    SET LR13 CR1 ;; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ;;
{% endmacro %}

{% macro tap(x) %}
    {% if padding %}
    BLT.S LR6 CR0 skip_x_{{x}} ;;
    BGE.S LR6 {{cr.input_dims}}.L skip_x_{{x}} ;;
    {% endif %}
     {% if dw and ip == 1 %}
     LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
     {% else %}
     SET LR10 LR14 ; SET LR11 LR6 ;;
    {% if ip > 1 %}
    {{imm('LR12', ip)}}
    B packed_test_{{x}} ;;
packed_step_{{x}}:
    SUB LR11 LR11 LR12 ; INC LR10 {{pitch}} ;;
packed_test_{{x}}:
    BGE.S LR11 LR12 packed_step_{{x}} ;;
    {% if not widepack %}{{scale('LR11', 'LR12', cin)}}{% endif %}
    {% else %}
    {{scale('LR11', 'LR12', chunks)}}
    ADD LR10 LR10 LR11 ; SET LR11 CR0 ;;
    {% endif %}
    {% if dw and ip > 1 %}
    ADD LR10 LR10 LR5 ;;
    {% if widepack %}
     BEQ LR11 CR0 aligned_{{x}} ;;
     INC LR10 {{cin//128}} ; SET LR11 CR0 ;;
aligned_{{x}}:
    {% endif %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    {% endif %}
     {% endif %}
     {% if dw %}
     LD.MULT R0 LR9 {{cr.weights}} ;;
     {% for d in range(digits) %}
     MULT.RC.VV {{'LR0' if ip == 1 else 'LR11'}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR9 1 {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% elif cin <= 8 %}
    LD.MULT R0 LR10 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ;;
    {% for c in range(cin) %}
    {% for d in range(digits) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR9 1 {% if c+1 < cin or not loop.last %}; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0{% endif %} ;;
    {% endfor %}
    {% if c + 1 < cin %}INC LR11 1 ;;{% endif %}
    {% endfor %}
    {% else %}
    SET LR12 {{cr.input_channels}} ; LD.MULT R0 LR10 {{cr.in0}} ;;
    ADD LR12 LR12 LR11 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ;;
    DEC LR11 1 ; DEC LR12 1 ;;
    {% if chunks > 1 %}SET LR13 CR0 ;; INC LR13 127 ;;{% endif %}
channel_{{x}}:
    {% for d in range(digits) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 {% if loop.first %}; INC LR11 1{% endif %}{% if loop.last and chunks == 1 %}; BLT.S LR11 LR12 channel_{{x}}{% endif %} ;;
    {% endfor %}
    {% if chunks > 1 %}
    BGE.S LR11 LR12 tap_done_{{x}} ;;
    BLT.S LR11 LR13 channel_{{x}} ;;
    SET LR11 CR0 ; INC LR10 1 ; DEC LR12 128 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    DEC LR11 1 ; B channel_{{x}} ;;
tap_done_{{x}}:
    {% endif %}
    {% endif %}
    {% if padding %}
    B next_x_{{x}} ;;
skip_x_{{x}}:
    ADD LR9 LR9 {{cr.tap_rows}} ;;
next_x_{{x}}:
    {% endif %}
     {% if x + 1 < kw %}INC LR6 1 {% if dw and ip == 1 %}; INC LR10 {{chunks}}{% endif %} ;;{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    {% if padding %}DEC LR3 {{padding}} ;;{% endif %}
y_loop:
    SET LR4 CR0 ;;
    {% if padding %}DEC LR4 {{padding}} ;;{% endif %}
x_loop:
    SET LR2 CR0 ; SET LR5 CR0 ;;
     INC LR2 2 ;;
block_loop:
    {{bias()}}
    SET LR7 LR3 ; SET LR8 LR3 ; SET LR9 LR2 ;;
    INC LR8 {{kh}} ; INC LR9 {{digits}} ;;
ky_loop:
    {% if padding %}
    BLT.S LR7 CR0 skip_y ;;
    BGE.S LR7 {{cr.input_dims}}.H skip_y ;;
    {% endif %}
    SET LR14 LR7 ; SET LR6 LR4 ;;
     {{scale('LR14', 'LR15', ((in0_d3+ip-1)//ip)*pitch)}}
     {% if dw and ip == 1 %}
     SET LR10 LR6 ;;
     {{scale('LR10', 'LR12', chunks)}}
     ADD LR10 LR10 LR14 ;;
     ADD LR10 LR10 LR5 ;;
     {% endif %}
    {% for x in range(kw) %}{{tap(x)}}{% endfor %}
    {% if padding %}
    B next_y ;;
skip_y:
    {% for x in range(kw) %}ADD LR9 LR9 {{cr.tap_rows}} ;;{% endfor %}
next_y:
    {% endif %}
    INC LR7 1 ;;
    BLT.S LR7 LR8 ky_loop ;;
    {{activate()}}
    {% if blocks > 1 and cout % 128 %}
    BGE.S LR5 {{cr.block_bounds}}.H tail_store ;;
    {% endif %}
    {% if blocks > 1 or cout % 128 == 0 %}
    ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% if blocks > 1 and cout % 128 %}B stored ;;{% endif %}
    {% if cout % 128 %}
tail_store:
    ACTIVATE.QUANTIZE generic {{cr.full_ds}}.H {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
    {% endif %}
stored:
    {% if blocks > 1 %}SET LR2 LR9 ; INC LR5 1 ;; BLT.S LR5 {{cr.block_bounds}}.L block_loop ;;{% endif %}
    INC LR4 {{stride}} ;;
    BLT.S LR4 {{cr.limits}}.L x_loop ;;
    INC LR3 {{stride}} ;;
    BLT.S LR3 {{cr.limits}}.H y_loop ;;
    HALT ;;
