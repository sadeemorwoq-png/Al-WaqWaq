Shader "Custom/NormalMappedTileAnimated-URP"
{
    Properties
    {
        _Color ("Color", Color) = (1,1,1,1)
        [PerRendererData] _MainTex ("Albedo (RGB)", 2D) = "white" {}
        _NormalMap ("Normal Map", 2D) = "bump" {}
        _MaskTex ("Mask", 2D) = "white" {}
        _EmissiveMap ("Emissive Map", 2D) = "white" {}
        [HideInInspector] _RendererColor ("RendererColor", Color) = (1,1,1,1)
        [HideInInspector] _Flip ("Flip", Vector) = (1,1,1,1)
        [Toggle(EMISSIVE_TEXTURE)] _EnabledEmissive ("Use Emissive?", Float) = 0
        [Space]
        _RandOffset ("Unique Offset", Range(0,1)) = 1
        [Space]
        _WindDir ("Wind Direction", Range(-1,1)) = 1
        _BendScale ("Bend Scale", Range(0,1)) = 1
        _SwayFreq ("Sway Freq", Range(0,20)) = 1
    }

    SubShader
    {
        Tags
        {
            "Queue" = "Transparent"
            "RenderType" = "Transparent"
            "RenderPipeline" = "UniversalPipeline"
            "DisableBatching" = "True"
        }

        Blend SrcAlpha OneMinusSrcAlpha, One OneMinusSrcAlpha
        Cull Off
        ZWrite Off

        // =====================================================
        // Pass 1: Universal2D — Main lit pass for 2D Renderer
        // =====================================================
        Pass
        {
            Name "Universal2D"
            Tags { "LightMode" = "Universal2D" }

            HLSLPROGRAM
            #include "Packages/com.unity.render-pipelines.universal/Shaders/2D/Include/Core2D.hlsl"

            #pragma vertex WindLitVertex
            #pragma fragment WindLitFragment

            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/Shaders/2D/Include/ShapeLightShared.hlsl"

            #pragma multi_compile_instancing
            #pragma multi_compile _ DEBUG_DISPLAY
            #pragma shader_feature EMISSIVE_TEXTURE

            struct Attributes
            {
                float3 positionOS   : POSITION;
                float2 uv           : TEXCOORD0;
                float3 normal       : NORMAL;
                half4  color        : COLOR;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS      : SV_POSITION;
                float2 uv              : TEXCOORD0;
                half2  lightingUV      : TEXCOORD1;
                half4  color           : COLOR;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            #include "Packages/com.unity.render-pipelines.universal/Shaders/2D/Include/CombinedShapeLightShared.hlsl"

            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);

            TEXTURE2D(_NormalMap);
            SAMPLER(sampler_NormalMap);

            TEXTURE2D(_MaskTex);
            SAMPLER(sampler_MaskTex);

            TEXTURE2D(_EmissiveMap);
            SAMPLER(sampler_EmissiveMap);

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                half4 _Flip;
                half  _RandOffset;
                half  _WindDir;
                half  _BendScale;
                half  _SwayFreq;
            CBUFFER_END

            // --- Wind sway math (ported from original) ---
            float4 CubicSmooth(float4 x)
            {
                return x * x * (3.0 - 2.0 * x);
            }

            float4 TriangleWave(float4 x)
            {
                return abs(frac(x + _RandOffset + 0.5) * 2.0 - 1.0);
            }

            float4 SineApproximation(float4 x)
            {
                return CubicSmooth(TriangleWave(x));
            }

            Varyings WindLitVertex(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                // Apply sprite flip
                input.positionOS.xy *= _Flip.xy;

                // --- Wind sway displacement ---
                float3 vPos = input.positionOS;
                float fLength = length(vPos);
                float fBF = vPos.y * _BendScale * ((SineApproximation(_Time.w * _SwayFreq) + 0.5) * 0.5);
                fBF += 1.0;
                fBF *= fBF;
                fBF = fBF * fBF - fBF;

                float3 vNewPos = vPos;
                vNewPos.x += _WindDir * fBF * saturate(vPos.y);
                vPos.xy = normalize(vNewPos.xy) * fLength;
                input.positionOS.xy = vPos.xy;

                // Transform
                o.positionCS = TransformObjectToHClip(input.positionOS);
                o.uv = input.uv;
                o.lightingUV = half2(ComputeScreenPos(o.positionCS / o.positionCS.w).xy);
                o.color = input.color * _Color * unity_SpriteColor;

                return o;
            }

            half4 WindLitFragment(Varyings input) : SV_Target
            {
                // Sample main texture
                half4 c = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, input.uv) * input.color;

                // Sample mask for 2D light system
                half4 mask = SAMPLE_TEXTURE2D(_MaskTex, sampler_MaskTex, input.uv);

                // Unpack normal map (standard DXT5nm format)
                half3 normalTS = UnpackNormal(SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, input.uv));

                // --- Black pixel outline hack (from original) ---
                if (length(c.rgb) < 0.001)
                {
                    normalTS = half3(0, 0, -1);
                    c.rgb = half3(0, 0, 0);
                }

                // Build SurfaceData2D & InputData2D for URP 2D lighting
                SurfaceData2D surfaceData;
                InputData2D inputData;
                InitializeSurfaceData(c.rgb, c.a, mask, normalTS, surfaceData);
                InitializeInputData(input.uv, input.lightingUV, inputData);

                // Get lit result from URP 2D light system
                half4 litResult = CombinedShapeLightShared(surfaceData, inputData);

                // --- Optional emissive (from original) ---
                #if EMISSIVE_TEXTURE
                    half4 emissive = SAMPLE_TEXTURE2D(_EmissiveMap, sampler_EmissiveMap, input.uv);
                    litResult.rgb += emissive.rgb;
                #endif

                return max(0, litResult);
            }
            ENDHLSL
        }

        // =====================================================
        // Pass 2: NormalsRendering — Outputs normals for 2D lights
        // =====================================================
        Pass
        {
            Name "NormalsRendering"
            Tags { "LightMode" = "NormalsRendering" }

            HLSLPROGRAM
            #include "Packages/com.unity.render-pipelines.universal/Shaders/2D/Include/Core2D.hlsl"

            #pragma vertex NormalsVertex
            #pragma fragment NormalsFragment

            #pragma multi_compile_instancing

            struct Attributes
            {
                float3 positionOS   : POSITION;
                float2 uv           : TEXCOORD0;
                float3 normal       : NORMAL;
                float4 tangent      : TANGENT;
                half4  color        : COLOR;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS      : SV_POSITION;
                float2 uv              : TEXCOORD0;
                half3  normalWS        : TEXCOORD1;
                half3  tangentWS       : TEXCOORD2;
                half3  bitangentWS     : TEXCOORD3;
                half4  color           : COLOR;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            #include "Packages/com.unity.render-pipelines.universal/Shaders/2D/Include/NormalsRenderingShared.hlsl"

            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);

            TEXTURE2D(_NormalMap);
            SAMPLER(sampler_NormalMap);

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                half4 _Flip;
                half  _RandOffset;
                half  _WindDir;
                half  _BendScale;
                half  _SwayFreq;
            CBUFFER_END

            float4 CubicSmooth(float4 x)  { return x * x * (3.0 - 2.0 * x); }
            float4 TriangleWave(float4 x)  { return abs(frac(x + _RandOffset + 0.5) * 2.0 - 1.0); }
            float4 SineApproximation(float4 x) { return CubicSmooth(TriangleWave(x)); }

            Varyings NormalsVertex(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                // Sprite flip
                input.positionOS.xy *= _Flip.xy;

                // Wind sway
                float3 vPos = input.positionOS;
                float fLength = length(vPos);
                float fBF = vPos.y * _BendScale * ((SineApproximation(_Time.w * _SwayFreq) + 0.5) * 0.5);
                fBF += 1.0;
                fBF *= fBF;
                fBF = fBF * fBF - fBF;
                float3 vNewPos = vPos;
                vNewPos.x += _WindDir * fBF * saturate(vPos.y);
                vPos.xy = normalize(vNewPos.xy) * fLength;
                input.positionOS.xy = vPos.xy;

                o.positionCS = TransformObjectToHClip(input.positionOS);
                o.uv = input.uv;
                o.normalWS = TransformObjectToWorldDir(input.normal);
                o.tangentWS = TransformObjectToWorldDir(input.tangent.xyz);
                o.bitangentWS = cross(o.normalWS, o.tangentWS) * input.tangent.w;
                o.color = input.color * _Color * unity_SpriteColor;

                return o;
            }

            half4 NormalsFragment(Varyings input) : SV_Target
            {
                half4 mainTex = input.color * SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, input.uv);
                half3 normalTS = UnpackNormal(SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, input.uv));

                // Black outline hack: override normal for black pixels
                if (length(mainTex.rgb) < 0.001)
                {
                    normalTS = half3(0, 0, -1);
                }

                return NormalsRenderingShared(mainTex, normalTS, input.tangentWS.xyz, input.bitangentWS.xyz, input.normalWS.xyz);
            }
            ENDHLSL
        }

        // =====================================================
        // Pass 3: UniversalForward — Fallback for non-2D rendering
        // =====================================================
        Pass
        {
            Name "UniversalForward"
            Tags { "LightMode" = "UniversalForward" "Queue" = "Transparent" "RenderType" = "Transparent" }

            HLSLPROGRAM
            #include "Packages/com.unity.render-pipelines.universal/Shaders/2D/Include/Core2D.hlsl"

            #pragma vertex UnlitVertex
            #pragma fragment UnlitFragment

            #pragma multi_compile_instancing
            #pragma shader_feature EMISSIVE_TEXTURE

            struct Attributes
            {
                float3 positionOS   : POSITION;
                float2 uv           : TEXCOORD0;
                float3 normal       : NORMAL;
                half4  color        : COLOR;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS      : SV_POSITION;
                float2 uv              : TEXCOORD0;
                half4  color           : COLOR;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            TEXTURE2D(_MainTex);
            SAMPLER(sampler_MainTex);

            TEXTURE2D(_EmissiveMap);
            SAMPLER(sampler_EmissiveMap);

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                half4 _Flip;
                half  _RandOffset;
                half  _WindDir;
                half  _BendScale;
                half  _SwayFreq;
            CBUFFER_END

            float4 CubicSmooth(float4 x)  { return x * x * (3.0 - 2.0 * x); }
            float4 TriangleWave(float4 x)  { return abs(frac(x + _RandOffset + 0.5) * 2.0 - 1.0); }
            float4 SineApproximation(float4 x) { return CubicSmooth(TriangleWave(x)); }

            Varyings UnlitVertex(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                input.positionOS.xy *= _Flip.xy;

                // Wind sway
                float3 vPos = input.positionOS;
                float fLength = length(vPos);
                float fBF = vPos.y * _BendScale * ((SineApproximation(_Time.w * _SwayFreq) + 0.5) * 0.5);
                fBF += 1.0;
                fBF *= fBF;
                fBF = fBF * fBF - fBF;
                float3 vNewPos = vPos;
                vNewPos.x += _WindDir * fBF * saturate(vPos.y);
                vPos.xy = normalize(vNewPos.xy) * fLength;
                input.positionOS.xy = vPos.xy;

                o.positionCS = TransformObjectToHClip(input.positionOS);
                o.uv = input.uv;
                o.color = input.color * _Color * unity_SpriteColor;

                return o;
            }

            half4 UnlitFragment(Varyings input) : SV_Target
            {
                half4 c = input.color * SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, input.uv);

                #if EMISSIVE_TEXTURE
                    half4 emissive = SAMPLE_TEXTURE2D(_EmissiveMap, sampler_EmissiveMap, input.uv);
                    c.rgb += emissive.rgb;
                #endif

                return c;
            }
            ENDHLSL
        }
    }

    Fallback "Universal Render Pipeline/2D/Sprite-Lit-Default"
}
