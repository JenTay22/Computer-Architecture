#include <jetson-utils/videoSource.h>
#include <jetson-utils/videoOutput.h>
#include "chrono"
#define PIXELS 921600


int main( int argc, char** argv ){
  // create input/output streams
  videoSource* input = videoSource::Create(argc, argv, ARG_POSITION(0));
  videoOutput* output = videoOutput::Create(argc, argv, ARG_POSITION(1));
  if ( !input )
  return 0;
  // capture/display loop
  while (true){
    uchar4* image = NULL; // can be uchar3, uchar4, float3, float4
    int status = 0; // see videoSource::Status
    
    if ( !input->Capture(&image, 1000, &status) ) {
      if (status == videoSource::TIMEOUT)
        continue;
      break; // EOS
    } 
    const auto start = std::chrono::steady_clock::now() ;
    for(int i = 0 ; i < PIXELS ; i++){
      int grey = 0.299*image[i].x + 0.587*image[i].y + 0.114*image[i].z ;
      image[i].x = grey ;
      image[i].y  = grey ;
      image[i].z  = grey ;
    }
    cudaDeviceSynchronize();
    
    
    if ( output != NULL ) {
      output->Render(image, input->GetWidth(), input->GetHeight());
      // Update status bar
      char str[256];
      sprintf(str, "Camera Viewer (%ux%u) | %0.1f FPS", input->GetWidth(),
      input->GetHeight(), output->GetFrameRate());
      output->SetStatus(str);
      // check if the user quit
      if (!output->IsStreaming()) {
        const auto end = std::chrono::steady_clock::now() ;
        double duration =  std::chrono::duration<double, std::milli>(end - start).count() ;
        printf("Elapsed time: %.2f \n", duration);
        break;
      }
    }
  }
}